const wifiTransferHtml = r'''<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>CovePlayer · Wi-Fi 传输</title>
<style>
:root{color-scheme:light dark;--surface:#f3f4f6;--accent:#111;--button-text:#fff}
@media(prefers-color-scheme:dark){:root{--surface:#1d1e21;--accent:#f5f5f7;--button-text:#000}}
body{font:16px system-ui,sans-serif;max-width:640px;margin:10vh auto;padding:20px}
h1{font-size:30px;letter-spacing:-1px}small{opacity:.7}
input,button,article,#zone{padding:16px;border-radius:16px;border:none;background:var(--surface);font:inherit}
button{background:var(--accent);color:var(--button-text);cursor:pointer}#zone{text-align:center;border:2px dashed #8887;padding:42px 10px}
#zone.over{border-color:var(--accent)}article{margin:12px 0;overflow-wrap:anywhere}progress{width:100%;accent-color:var(--accent)}
.error{color:#ed5047}p{font-size:14px}
</style><body><small>CovePlayer</small><h1>Wi-Fi 传输</h1>
<form><input placeholder="设备上的 6 位配对码" inputmode="numeric" maxlength="6" required pattern="[0-9]{6}"> <button>连接</button><p class="error"></p></form>
<main hidden><div id="zone">拖放文件到这里<p>支持视频、字幕、弹幕和字体</p><button>选择文件</button><input type="file" multiple hidden></div><section></section></main>
<script>
const find = selector => document.querySelector(selector);
const form = find('form');
const pin = find('input');
const zone = find('#zone');
const picker = find('[type=file]');
let code = '';
let queue = Promise.resolve();

form.onsubmit = async event => {
  event.preventDefault();
  code = pin.value;
  try {
    const response = await fetch('/api/pair', {
      method: 'POST', headers: {'X-Pair-Code': code}
    });
    if (!response.ok) throw Error(await response.text());
    form.hidden = true;
    find('main').hidden = false;
  } catch (error) {
    find('form p').textContent = error.message;
  }
};
if (location.hash) {
  pin.value = location.hash.slice(1);
  history.replaceState(null, '', '/');
  form.requestSubmit();
}

function upload(file, bar, label) {
  return new Promise(done => {
    const request = new XMLHttpRequest();
    const start = performance.now();
    request.open('POST', '/api/upload?name=' + encodeURIComponent(file.name));
    request.setRequestHeader('X-Pair-Code', code);
    request.upload.onprogress = event => {
      bar.value = event.loaded / Math.max(file.size, 1);
      const elapsed = Math.max(performance.now() - start, 1);
      const speed = event.loaded * 1000 / 1048576 / elapsed;
      label.textContent = Math.floor(bar.value * 100) + '% · ' + speed.toFixed(1) + ' MB/s';
    };
    request.onloadend = () => {
      if (request.status === 201) {
        bar.value = 1;
        label.textContent = '已接收 · ' + request.responseText;
      } else {
        label.className = 'error';
        label.textContent = request.responseText || '连接已断开，请重新配对';
      }
      done();
    };
    request.send(file);
  });
}
function add(files) {
  for (const file of files) {
    const card = document.createElement('article');
    const bar = document.createElement('progress');
    const label = document.createElement('small');
    bar.value = 0;
    label.textContent = '等待传输';
    card.append(file.name, bar, label);
    find('section').append(card);
    queue = queue.then(() => upload(file, bar, label)).catch(error => {
      label.className = 'error';
      label.textContent = error.message;
    });
  }
}
find('#zone button').onclick = () => picker.click();
picker.onchange = () => {
  add(picker.files);
  picker.value = '';
};
zone.ondragover = event => {
  event.preventDefault();
  zone.className = 'over';
};
zone.ondragleave = () => zone.className = '';
zone.ondrop = event => {
  event.preventDefault();
  zone.className = '';
  add(event.dataTransfer.files);
};
</script></body></html>''';
