import { readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';

// Review packaging after a separately recorded Flutter compilation only.
// Never upgrades acceptance, enables production, or changes compiled Dart.
export function prepareReviewWeb(web, sourceCommit, { version = '1.0.24+24', channel = 'v24' } = {}) {
  if (!/^\d+\.\d+\.\d+\+\d+$/.test(version)) throw new Error('Invalid compiled app version');
  if (!/^[a-f0-9]{40}$/.test(sourceCommit)) throw new Error('Full source commit required');
  const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
  const main = resolve(web, 'main.dart.js');
  const bootPath = resolve(web, 'flutter_bootstrap.js');
  const indexPath = resolve(web, 'index.html');
  const hash = () => createHash('sha256').update(readFileSync(main)).digest('hex');
  const before = hash();
  let boot = readFileSync(bootPath, 'utf8');
  let index = readFileSync(indexPath, 'utf8');
  if (boot.includes('{{flutter_js}}') || index.includes('$FLUTTER_BASE_HREF')) {
    throw new Error('A compiled Flutter web artifact is required');
  }
  if (!boot.includes('_flutter.buildConfig') || !boot.includes('_flutter.loader.load(')) {
    throw new Error('Unknown Flutter bootstrap format');
  }
  if(!['v24','v25','v26'].includes(channel))throw new Error('Unknown review channel');
  const release = `${channel}-review-${before.slice(0, 16)}`;
  boot = boot.replace(/"mainJsPath":"main\.dart\.js(?:\?v=[^"\s]+)?"/g,
    `"mainJsPath":"main.dart.js?v=${release}"`);
  if (!boot.includes(`main.dart.js?v=${release}`)) {
    throw new Error('Cannot bind bootstrap to exact compiled JS');
  }
  const start = boot.indexOf('_flutter.loader.load(', boot.indexOf('_flutter.buildConfig'));
  if (start < 0) throw new Error('Unrecognized loader');
  boot = boot.slice(0, start) + '_flutter.loader.load({config:{canvasKitBaseUrl:"canvaskit/"}});\n';
  index = index.replace(/content="source"/, `content="${release}"`)
    .replace('alaber_startup.js?v=source', `alaber_startup.js?v=${release}`)
    // The preload and the executed loader must share one cache key.
    .replace('href="main.dart.js" as="script"', `href="main.dart.js?v=${release}" as="script"`)
    .replace(/<title>[^<]*<\/title>/, '<title>Yemen fast</title>');
  if (!index.includes(`content="${release}"`) || !index.includes('alaber_startup.js?v=' + release)) {
    throw new Error('Missing review release identity');
  }
  copyFileSync(resolve(root, 'app/web/alaber_startup.js'), resolve(web, 'alaber_startup.js'));
  copyFileSync(resolve(root, 'app/web/alaber_retire_worker.js'), resolve(web, 'flutter_service_worker.js'));
  writeFileSync(bootPath, boot);
  writeFileSync(indexPath, index);
  writeFileSync(resolve(web, '200.html'), index);
  if (before !== hash()) throw new Error('Compiled application unexpectedly modified');
  const manifest = {
    release, version, purpose: 'user_authorized_local_review_build',
    source_commit: sourceCommit, main_js_sha256: before,
    packaging_changes_compiled_dart: false,
    local_offline_review: true, production_ready: false, release_allowed: false,
    backend_deployed: false, accepted_gates: channel!=='v24'?null:15, total_gates: channel!=='v24'?null:38,
    deferred_acceptance: 'docs/quality-round18-build-stage/deferred-work.json',
    storage_notice: 'Browser data belongs to this origin; older site data is not migrated or deleted.',
  };
  writeFileSync(resolve(web, 'release.json'), JSON.stringify(manifest, null, 2) + '\n');
  return manifest;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const arg = name => { const i = process.argv.indexOf(name); return i < 0 ? null : process.argv[i + 1]; };
  const web = arg('--web-dir');
  const commit = arg('--source-commit');
  if (!web || !commit || !existsSync(web)) throw new Error('--web-dir and --source-commit required');
  console.log(JSON.stringify(prepareReviewWeb(resolve(web), commit, { version: arg('--version') ?? '1.0.24+24', channel: arg('--channel') ?? 'v24' }), null, 2));
}
