async function runWidget(input) {
  const job = JSON.parse(input)
  const pending = new Map()
  let serial = 0
  window.coveReply = (id, ok, text) => {
    const task = pending.get(id)
    pending.delete(id)
    if (task) ok ? task.resolve(JSON.parse(text)) : task.reject(new Error(text))
  }
  const send = options => new Promise((resolve, reject) => {
    pending.set(++serial, {resolve, reject})
    CoveBridge.send(serial, JSON.stringify(options))
  })
  const logs = []
  function stringify(value) {
    let text
    try { text = typeof value === 'string' ? value : JSON.stringify(value) } catch (_) { return '[对象]' }
    return String(text)
  }
  function redact(text) {
    return text.replace(/https?:\/\/[^\s"']+/gi, url => url.split(/[?#]/)[0])
      .replace(/(?:token|authorization|cookie|password|api[_-]?key|bearer|secret)[\s\S]*/ig, '[已隐藏]')
  }
  const logger = {}
  for (const level of ['log','info','warn','error','debug']) {
    logger[level] = (...args) => {
      if (logs.length < 50) logs.push(level + ' ' + redact(args.map(stringify).join(' ')).slice(0, 500))
    }
  }
  window.console = logger
  const values = new Map(Object.entries(job.storage || {}))
  const storage = {
    get: (key, fallback = null) => values.has(String(key)) ? values.get(String(key)) : fallback,
    set: (key, value) => { values.set(String(key), value) },
    keys: () => Array.from(values.keys()),
    remove: key => values.delete(String(key)), clear: () => values.clear(),
    getAsync: async (...args) => storage.get(...args),
    setAsync: async (...args) => storage.set(...args),
    removeAsync: async key => storage.remove(key)
  }
  const namespaces = new Map(Object.entries(job.shared || {}).map(([ns, obj]) => [ns, new Map(Object.entries(obj))]))
  const changes = []
  const sharedCache = {
    get: (ns, key) => namespaces.get(String(ns))?.get(String(key)) ?? null,
    keys: ns => Array.from(namespaces.get(String(ns))?.keys() || []),
    set(ns, key, value) {
      ns = String(ns); key = String(key)
      if (!namespaces.has(ns)) namespaces.set(ns, new Map())
      const group = namespaces.get(ns)
      if (value == null) group.delete(key)
      else group.set(key, value)
      changes.push([ns, key, value ?? null])
    },
    remove: (ns, key) => sharedCache.set(ns, key, null)
  }
  async function request(options) {
    const response = await send(options)
    if (!response.ok) {
      const error = new Error('HTTP ' + response.status + ': ' + response.body.slice(0, 160))
      error.response = response
      throw error
    }
    return response
  }
  const http = {request}
  for (const method of ['get','delete']) {
    http[method] = (url, options) => request({...options, decodable:true, url, method})
  }
  for (const method of ['post','put','patch']) {
    http[method] = (url, data, options) => request({...options, decodable:true, url, data, method})
  }
  const parse = html => new DOMParser().parseFromString(html, 'text/html')
  function decorate(element) {
    if (!element) return null
    const attrs = Object.fromEntries(Array.from(element.attributes, a => [a.name,a.value]))
    return {element, tag:element.localName, text:element.textContent.trim(), html:element.innerHTML,
      outerHtml:element.outerHTML, attributes:attrs, attrs, id:element.id,
      className:element.className, classes:Array.from(element.classList)}
  }
  const node = input => input?.element || input
  const dom = {
    parse, select: (el, selector) => Array.from(node(el).querySelectorAll(selector), decorate),
    selectFirst: (el, selector) => decorate(node(el).querySelector(selector)),
    text: el => node(el)?.textContent?.trim() || '', html: el => node(el)?.innerHTML || '',
    attr: (el, name) => node(el)?.getAttribute(name) || '', remove: el => node(el)?.remove?.()
  }
  function load(html) {
    const doc = parse(html)
    class Selection extends Array {
      static get [Symbol.species]() { return Array }
      get(i) { return i == null ? Array.from(this) : this[i < 0 ? this.length + i : i] }
      eq(i) { return $(this.get(i)) }
      first() { return this.eq(0) }
      last() { return this.eq(-1) }
      find(selector) { return $(selector, this) }
      each(fn) { this.some((el,i) => fn.call(el,i,el) === false); return this }
      map(fn) { return Selection.from(this.flatMap((el,i) => fn.call(el,i,el) ?? [])) }
      traverse(key, selector) {
        const nodes = this.flatMap(el => key === 'children' ? Array.from(el.children) : el[key] || [])
        return Selection.from(new Set(nodes.filter(el => !selector || el.matches(selector))))
      }
      children(s) { return this.traverse('children',s) }
      parent(s) { return this.traverse('parentElement',s) }
      next(s) { return this.traverse('nextElementSibling',s) }
      prev(s) { return this.traverse('previousElementSibling',s) }
      text() { return Array.from(this, el => el.textContent).join('') }
      html() { return this[0]?.innerHTML ?? null }
      attr(key) { return this[0]?.getAttribute(key) ?? undefined }
      hasClass(name) { return this.some(el => el.classList.contains(name)) }
    }
    function $(value, context = doc) {
      if (typeof value !== 'string') return Selection.from(Array.isArray(value) ? value : value ? [node(value)] : [])
      const roots = typeof context === 'string' ? $(context) : $(node(context))
      return Selection.from(new Set(roots.flatMap(root => Array.from(root.querySelectorAll(value)))))
    }
    return $
  }
  let metadata
  function i18n(text) {
    const lang = job.language.toLowerCase().replace(/_/g,'-')
    const keys = [lang]
    if (lang.startsWith('zh')) keys.push(/hant|tw|hk|mo/.test(lang) ? 'zh-hant' : 'zh-hans')
    keys.push(lang.split('-')[0])
    const dict = metadata?.i18n || {}
    for (const key of keys) {
      const match = Object.keys(dict).find(k => k.toLowerCase().replace(/_/g,'-') === key)
      if (match && typeof dict[match][text] === 'string') return dict[match][text]
    }
    return text
  }
  window.Widget = {http, storage, sharedCache, dom, html:{load}, i18n,
    tmdb:{get:(path,options) => send({...options,tmdb:path})}}
  window.fetch = async (url, options) => {
    const response = await send({...options, url:String(url)})
    return new Response(response.body, {status:response.status, headers:response.headers})
  }
  try {
    const read = new Function('var module = { exports: {} }; var exports = module.exports;\n' + job.script +
      '\n;return [typeof WidgetMetadata !== "undefined" ? WidgetMetadata : module.exports.WidgetMetadata || module.exports, __coveFunction => eval(__coveFunction), module.exports]')
    const [meta, lookup, exported] = read()
    metadata = meta
    let data = meta
    if (job.fn) {
      const name = job.fn
      if (!/^[a-zA-Z_$][\w$]*(\.[a-zA-Z_$][\w$]*)*$/.test(name) ||
          (name !== 'loadDetail' && !meta.modules.some(m => m.functionName === name))) throw Error('组件未声明该模块')
      let fn = exported[name]
      if (typeof fn !== 'function') fn = lookup(name)
      data = await fn(name === 'loadDetail' ? job.params.link : job.params)
    }
    CoveBridge.send(0, JSON.stringify({data, logs, changes, storage:Object.fromEntries(values)}))
  } catch (error) {
    CoveBridge.send(0, JSON.stringify({logs, error:'组件执行失败'}))
  }
}
