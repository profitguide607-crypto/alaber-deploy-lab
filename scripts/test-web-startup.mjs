import assert from 'node:assert/strict';
import { readFileSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { test } from 'node:test';

const root=resolve(import.meta.dirname,'..');
test('static packaging changes loader only and never the compiled application',()=>{
 const dir=mkdtempSync(resolve(tmpdir(),'alaber-static-'));
 try {
  const main='/* existing verified v23 bytes */';
  writeFileSync(resolve(dir,'main.dart.js'),main);
  writeFileSync(resolve(dir,'index.html'),'<base href="/">');
  writeFileSync(resolve(dir,'flutter_bootstrap.js'),'_flutter.buildConfig={"builds":[{"mainJsPath":"main.dart.js"}]};\n_flutter.loader.load({serviceWorkerSettings:{serviceWorkerVersion:"old"}});');
  const output=JSON.parse(execFileSync(process.execPath,[resolve(root,'scripts/prepare-web-release.mjs'),'--web-dir',dir],{encoding:'utf8'}));
  assert.equal(output.compiled_bytes_unchanged,true);
  assert.equal(readFileSync(resolve(dir,'main.dart.js'),'utf8'),main);
  const boot=readFileSync(resolve(dir,'flutter_bootstrap.js'),'utf8');
  assert.ok(boot.includes('main.dart.js?v=v23-'));
  assert.ok(boot.includes('canvasKitBaseUrl:"canvaskit/"'));
  assert.ok(!boot.includes('serviceWorkerSettings'));
  const index=readFileSync(resolve(dir,'index.html'),'utf8');
  assert.ok(index.includes('alaber_startup.js?v=v23-'));
  assert.ok(!index.includes('$FLUTTER_BASE_HREF'));
 } finally {rmSync(dir,{recursive:true,force:true});}
});
test('startup retires only Flutter asset caches and preserves private storage',()=>{
 const js=readFileSync(resolve(root,'app/web/alaber_startup.js'),'utf8');
 assert.ok(js.indexOf('r.unregister()')<js.indexOf('await finish()'));
 for(const dangerous of ['indexedDB.deleteDatabase','localStorage.clear','sessionStorage.clear']) assert.ok(!js.includes(dangerous));
 assert.ok(js.includes("['flutter-app-cache','flutter-temp-cache','flutter-app-manifest']"));
 const template=readFileSync(resolve(root,'app/web/flutter_bootstrap.js'),'utf8');
 assert.ok(template.includes('{{flutter_js}}'));assert.ok(!template.includes('serviceWorkerSettings'));
});
