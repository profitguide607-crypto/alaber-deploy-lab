import { readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';

// Static packaging ONLY. Does not run Flutter, change compiled Dart, touch
// IndexedDB, or remove data. Also usable after the next authorized web build.
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const option=process.argv.indexOf('--web-dir');
if(option<0 || !process.argv[option+1]) throw new Error('--web-dir is required');
const web=resolve(process.argv[option+1]);
const main=resolve(web,'main.dart.js');
if(!existsSync(main)) throw new Error('A previously built web artifact is required');
const digest=()=>createHash('sha256').update(readFileSync(main)).digest('hex');
const before=digest(),release=`v23-${before.slice(0,16)}`;
for(const name of ['alaber_startup.js']) copyFileSync(resolve(root,'app/web',name),resolve(web,name));
copyFileSync(resolve(root,'app/web/alaber_retire_worker.js'),resolve(web,'flutter_service_worker.js'));
let boot=readFileSync(resolve(web,'flutter_bootstrap.js'),'utf8');
if(boot.includes('{{flutter_js}}')) throw new Error('Refusing an unrendered bootstrap template');
boot=boot.replace(/"mainJsPath":"main\.dart\.js(?:\?v=[^"\s]+)?"/g,`"mainJsPath":"main.dart.js?v=${release}"`);
const start=boot.indexOf('_flutter.loader.load(',boot.indexOf('_flutter.buildConfig'));
if(start<0) throw new Error('Unknown bootstrap layout');
boot=boot.slice(0,start)+'_flutter.loader.load({config:{canvasKitBaseUrl:"canvaskit/"}});\n';
writeFileSync(resolve(web,'flutter_bootstrap.js'),boot);
let index=readFileSync(resolve(root,'app/web/index.html'),'utf8');
index=index.replace('content="source"',`content="${release}"`)
 .replace('alaber_startup.js?v=source',`alaber_startup.js?v=${release}`)
 // Flutter substitutions already present in the compiled artifact are retained.
 .replace('<base href="$FLUTTER_BASE_HREF">',readFileSync(resolve(web,'index.html'),'utf8').match(/<base href="[^"]*">/)?.[0]??'<base href="/">');
writeFileSync(resolve(web,'index.html'),index);
if(existsSync(resolve(web,'200.html'))) writeFileSync(resolve(web,'200.html'),index);
if(before!==digest()) throw new Error('Unexpected main.dart.js modification');
writeFileSync(resolve(web,'release.json'),JSON.stringify({release,version:'1.0.23+23',main_js_sha256:before,
  dart_rebuilt:false,cache_repair_only:true},null,2));
console.log(JSON.stringify({release,main_js_sha256:before,compiled_bytes_unchanged:true}));
