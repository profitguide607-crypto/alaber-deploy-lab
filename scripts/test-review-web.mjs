import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { resolve } from 'node:path';
import { prepareReviewWeb } from './prepare-review-web.mjs';

const sha = 'f'.repeat(40);
function fixture() {
  const dir = mkdtempSync(resolve(tmpdir(), 'alaber-review-contract-'));
  writeFileSync(resolve(dir, 'main.dart.js'), '/* inert compiler-output fixture */');
  writeFileSync(resolve(dir, 'index.html'), '<html><head><meta name="alaber-release" content="source"><base href="/"><title>AlABER</title></head><body><script src="alaber_startup.js?v=source"></script></body></html>');
  writeFileSync(resolve(dir, 'flutter_bootstrap.js'), '_flutter.buildConfig={"builds":[{"mainJsPath":"main.dart.js"}]};\n_flutter.loader.load({serviceWorkerSettings:{serviceWorkerVersion:"old"}});');
  return dir;
}
function using(fn) { const dir = fixture(); try { fn(dir); } finally { rmSync(dir, { recursive: true, force: true }); } }
test('review package preserves compiled bytes and identifies v24 not production', () => using(dir => {
  const before = readFileSync(resolve(dir, 'main.dart.js'));
  const manifest = prepareReviewWeb(dir, sha);
  assert.deepEqual(readFileSync(resolve(dir, 'main.dart.js')), before);
  assert.match(manifest.release, /^v24-review-[a-f0-9]{16}$/);
  assert.equal(manifest.source_commit, sha);
  assert.equal(manifest.production_ready, false);
  assert.equal(manifest.release_allowed, false);
  assert.equal(manifest.local_offline_review, true);
  assert.equal(manifest.version, '1.0.24+24');
}));
test('compiled loader uses same-origin CanvasKit without active service worker', () => using(dir => {
  const manifest = prepareReviewWeb(dir, sha);
  const boot = readFileSync(resolve(dir, 'flutter_bootstrap.js'), 'utf8');
  assert.ok(boot.includes('main.dart.js?v=' + manifest.release));
  assert.ok(boot.includes('canvasKitBaseUrl:"canvaskit/"'));
  assert.ok(!boot.includes('serviceWorkerSettings'));
}));
test('customer UI has no build overlay or version title; SPA fallback matches', () => using(dir => {
  prepareReviewWeb(dir, sha);
  const index = readFileSync(resolve(dir, 'index.html'), 'utf8');
  assert.ok(!index.includes('alaber-review-build'));
  assert.ok(!index.includes('غير معتمدة للإنتاج'));
  assert.ok(index.includes('<title>Yemen fast</title>'));
  assert.equal(index, readFileSync(resolve(dir, '200.html'), 'utf8'));
}));
test('incomplete source commit rejected before packaging', () => using(dir => {
  const before = readFileSync(resolve(dir, 'flutter_bootstrap.js'), 'utf8');
  assert.throws(() => prepareReviewWeb(dir, 'old'), /Full source commit/);
  assert.equal(readFileSync(resolve(dir, 'flutter_bootstrap.js'), 'utf8'), before);
}));
test('uncompiled loader template rejected without changing output', () => using(dir => {
  writeFileSync(resolve(dir, 'flutter_bootstrap.js'), '{{flutter_js}}');
  assert.throws(() => prepareReviewWeb(dir, sha), /compiled Flutter/);
}));
test('retirement code preserves private storage', () => using(dir => {
  prepareReviewWeb(dir, sha);
  for (const file of ['alaber_startup.js', 'flutter_service_worker.js']) {
    const code = readFileSync(resolve(dir, file), 'utf8');
    for (const forbidden of ['indexedDB.deleteDatabase', 'localStorage.clear', 'sessionStorage.clear']) {
      assert.ok(!code.includes(forbidden));
    }
  }
}));

test('compiled product version can match 3.1 without changing the site identity or production gates',()=>using(dir=>{
 const manifest=prepareReviewWeb(dir,sha,{version:'3.1.0+31'});
 assert.equal(manifest.version,'3.1.0+31');assert.equal(manifest.production_ready,false);
 assert.ok(readFileSync(resolve(dir,'index.html'),'utf8').includes('<title>Yemen fast</title>'));
}));
test('invalid compiled version is rejected without changing output',()=>using(dir=>{
 const before=readFileSync(resolve(dir,'flutter_bootstrap.js'));
 assert.throws(()=>prepareReviewWeb(dir,sha,{version:'invalid'}),/Invalid compiled app version/);
 assert.deepEqual(readFileSync(resolve(dir,'flutter_bootstrap.js')),before);
}));

test('review preload shares the exact compiled loader URL without changing Dart', () => using(dir => {
  const path = resolve(dir, 'index.html');
  writeFileSync(path, readFileSync(path, 'utf8').replace('</head>', '<link rel="preload" href="main.dart.js" as="script"></head>'));
  const before = readFileSync(resolve(dir, 'main.dart.js'));
  const manifest = prepareReviewWeb(dir, sha, {version:'3.1.0+37',channel:'v25'});
  const index = readFileSync(path, 'utf8');
  assert.ok(index.includes(`href="main.dart.js?v=${manifest.release}" as="script"`));
  assert.ok(!index.includes('href="main.dart.js" as="script"'));
  assert.deepEqual(readFileSync(resolve(dir, 'main.dart.js')), before);
}));

test('v26 review is separate from v25 and never asserts production acceptance',()=>using(dir=>{
 const manifest=prepareReviewWeb(dir,sha,{version:'3.1.0+55',channel:'v26'});
 assert.ok(manifest.release.startsWith('v26-review-'));assert.equal(manifest.production_ready,false);
 assert.equal(manifest.backend_deployed,false);assert.equal(manifest.accepted_gates,null);assert.equal(manifest.release_allowed,false);
}));
