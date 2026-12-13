from pathlib import Path
import subprocess,time,json,resource
O=Path('/home/user/round17-closure');B=Path('/home/user/sdk/flutter/bin/cache/dart-sdk/bin')
cmd=[str(B/'dartaotruntime'),'--old_gen_heap_size=1250',str(B/'snapshots/dart2js_aot.dart.snapshot'),'--platform-binaries=/home/user/sdk/flutter/bin/cache/flutter_web_sdk/kernel','--invoker=flutter_tool','-Ddart.vm.product=true','-DAPI_BASE_URL=http://127.0.0.1:18616/v1','-DFLUTTER_WEB_USE_SKIA=true','-DFLUTTER_WEB_USE_SKWASM=false','--no-source-maps','--native-null-assertions','-O1','--minify','-o',str(O/'compiler-probe/main.dart.js'),'/home/user/proj/extracted/Alaber-A26.20.206-main/app/.dart_tool/flutter_build/bd304f72800a9370cc87d3b817d3b7ec/app.dill']
start=time.monotonic()
with (O/'compiler-heap-O1.txt').open('w') as f:p=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
result={'command':cmd,'exit_code':p.returncode,'elapsed_seconds':time.monotonic()-start,'child_max_rss_kib':resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,'output_exists':(O/'compiler-probe/main.dart.js').exists()}
(O/'compiler-heap-O1-result.json').write_text(json.dumps(result,indent=2));print(json.dumps(result,indent=2));print((O/'compiler-heap-O1.txt').read_text()[-3000:])
