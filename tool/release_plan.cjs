async function versions(github, repo) {
  const {data: stable} = await github.rest.repos.getLatestRelease(repo);
  const match = /^v(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$/.exec(stable.tag_name);
  if (!match) throw new Error('无法识别当前正式版');
  const next = [match[1], match[2], Number(match[3]) + 1].join('.');
  return {stable, next};
}

async function candidates(github, repo, next) {
  const {data} = await github.rest.repos.listReleases({...repo, per_page: 100});
  const suffixes = ['_arm64-v8a.apk', '_armeabi-v7a.apk', '_x64_portable.zip', '_x64_installer.exe', 'release-manifest.json'];
  return data.filter(item => !item.draft && item.prerelease &&
    item.tag_name.startsWith('v' + next + '-dev.') &&
    /^[1-9][0-9]{0,8}$/.test(item.tag_name.split('-dev.')[1]) &&
    suffixes.every(suffix => item.assets.some(asset =>
      asset.state === 'uploaded' && asset.size > 0 && asset.name.endsWith(suffix))))
    .sort((left, right) => right.tag_name.localeCompare(left.tag_name, 'en', {numeric: true}));
}

async function verifiedSource(github, repo, release) {
  const {data: ref} = await github.rest.git.getRef({...repo, ref: 'tags/' + release.tag_name});
  if (ref.object.type !== 'commit' || ref.object.sha !== release.target_commitish) return null;
  const {data} = await github.rest.actions.listWorkflowRuns({
    ...repo, workflow_id: 'ci.yml', head_sha: ref.object.sha, event: 'push', branch: 'main',
  });
  return data.workflow_runs[0]?.conclusion === 'success' ? ref.object.sha : null;
}

async function updateChannels({github, context, core}) {
  const repo = context.repo;
  const {stable, next} = await versions(github, repo);
  const builds = await candidates(github, repo, next);
  const base = stable.tag_name.slice(1);
  const preview = builds[0]?.tag_name.slice(1) || base;
  const path = 'channels.json';
  let prior;
  try {
    const {data} = await github.rest.repos.getContent({...repo, path, ref: 'channels'});
    prior = data;
  } catch (error) {
    if (error.status !== 404) throw error;
  }
  const previous = prior ? JSON.parse(Buffer.from(prior.content, 'base64').toString()) : {};
  if (previous.stable === base && previous.preview === preview &&
      Object.keys(previous).length === 2) return;
  const message = '正式版 ' + base + '，尝鲜版 ' + preview;
  const content = JSON.stringify({stable: base, preview});
  if (prior) {
    await github.rest.repos.createOrUpdateFileContents({
      ...repo, path, message, branch: 'channels', sha: prior.sha,
      content: Buffer.from(content).toString('base64'),
    });
  } else {
    const {data: tree} = await github.rest.git.createTree({
      ...repo, tree: [{path, mode: '100644', type: 'blob', content}],
    });
    const {data: commit} = await github.rest.git.createCommit({...repo, message, tree: tree.sha, parents: []});
    await github.rest.git.createRef({...repo, ref: 'refs/heads/channels', sha: commit.sha});
  }
  core.info(message);
}

async function plan({github, context, core}) {
  const repo = context.repo;
  const inputs = context.payload.inputs || {};
  const signedAndroid = String(inputs.signed_android) === 'true';
  const tag = context.ref.startsWith('refs/tags/') && context.eventName === 'push';
  const weekly = context.eventName === 'schedule';
  const operation = tag || weekly ? 'stable'
    : context.eventName === 'push' ? 'preview' : inputs.publish || 'none';
  if (!['stable', 'preview', 'preview_build', 'none'].includes(operation)) throw new Error('未知发布方式');
  if (operation !== 'none' && signedAndroid) {
    throw new Error('验收包不能同时公开发布');
  }
  if (!tag && (operation !== 'none' || signedAndroid) && context.ref !== 'refs/heads/main') {
    throw new Error('手动签名和发布仅允许 main');
  }
  const {stable, next} = await versions(github, repo);
  // 第 67 次运行已生成签名验收包 4040，后续自动构建须保持递增。
  const runsSinceDev78 = Number(process.env.GITHUB_RUN_NUMBER) - 67;
  let build = 4040 + runsSinceDev78;
  let version = next;
  let source = context.sha;
  let stage = operation;
  if (tag) {
    version = context.ref.slice('refs/tags/v'.length);
    if (!/^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$/.test(version) ||
        version.localeCompare(next, 'en', {numeric: true}) < 0) throw new Error('正式标签必须高于现有正式版');
  } else if (weekly) {
    const [latest] = await candidates(github, repo, next);
    if (!latest || Date.now() - Date.parse(latest.published_at) < 3 * 86400000) return;
    source = await verifiedSource(github, repo, latest);
    if (!source) return;
  } else if (operation === 'preview_build' ||
      (operation === 'preview' && context.eventName === 'workflow_dispatch')) {
    const pubspec = require('node:fs').readFileSync('pubspec.yaml', 'utf8');
    const declared = /^version: (\d+\.\d+\.\d+-dev\.\d+)\+(\d+)\s*$/m.exec(pubspec);
    if (!declared || !declared[1].startsWith(next + '-dev.')) {
      throw new Error('请先在 pubspec.yaml 设置下一版尝鲜版本号和构建号');
    }
    version = declared[1];
    build = Number(declared[2]);
    if (operation === 'preview') {
      const [latest] = await candidates(github, repo, next);
      if (latest && latest.tag_name.localeCompare('v' + version, 'en', {numeric: true}) >= 0) {
        throw new Error('尝鲜版本号必须高于已发布版本');
      }
    }
    stage = 'preview';
  } else if (operation === 'preview') {
    version += '-dev.' + (78 + runsSinceDev78);
  } else if (operation === 'none') {
    stage = 'internal';
    version = stable.tag_name.slice(1) + '-' + context.sha.slice(0, 9);
  }
  core.setOutput('source', source);
  core.setOutput('version', version);
  core.setOutput('build', build);
  core.setOutput('stage', stage);
  core.setOutput('publish', operation === 'stable' || operation === 'preview');
}

module.exports = {plan, updateChannels};
