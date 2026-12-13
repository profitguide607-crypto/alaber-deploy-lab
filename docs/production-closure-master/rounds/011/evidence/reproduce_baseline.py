from pathlib import Path
import subprocess, json, hashlib
repo=Path('/home/user/proj/extracted/Alaber-A26.20.206-main')
app=repo/'app'; out=Path('/home/user/closure011/evidence')
rel='app/lib/modules/messaging/infrastructure/messaging_provider.dart'
p=repo/rel
final=p.read_bytes()
baseline=subprocess.check_output(['git','show','e11a2b4e561d49cb27ca88510fc0259e570110ab:'+rel],cwd=repo)
try:
    p.write_bytes(baseline)
    with (out/'baseline-final-harness.log').open('w') as f:
        result=subprocess.run(['/home/user/sdk/flutter/bin/flutter','test','--no-pub','test/core/messaging_transport_boundary_readonly_test.dart','--reporter','expanded'],cwd=app,stdout=f,stderr=subprocess.STDOUT,timeout=90)
    (out/'baseline-final-harness.exit').write_text(str(result.returncode)+'\n')
finally:
    p.write_bytes(final)
assert p.read_bytes()==final
(out/'reproduction-provenance.json').write_text(json.dumps({'baseline':'e11a2b4e561d49cb27ca88510fc0259e570110ab','test_harness_sha256':hashlib.sha256((app/'test/core/messaging_transport_boundary_readonly_test.dart').read_bytes()).hexdigest(),'baseline_source_sha256':hashlib.sha256(baseline).hexdigest(),'restored_final_source_sha256':hashlib.sha256(final).hexdigest(),'final_source_restored':True,'network':'adapter-only; no sockets or real server','baseline_test_exit':result.returncode},indent=2)+'\n')
print('BASELINE_FINAL_HARNESS_EXIT='+str(result.returncode))
print('FINAL_PRODUCT_SOURCE_RESTORED=true')
