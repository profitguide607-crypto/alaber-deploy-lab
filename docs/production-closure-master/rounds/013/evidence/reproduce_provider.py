from pathlib import Path
import subprocess,hashlib,json
r=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');a=r/'app';e=Path('/home/user/closure013/evidence');p=r/'app/lib/modules/messaging/infrastructure/messaging_provider.dart'
final=p.read_bytes();base='7c94e659bbd145b661598baa7594e341100c5bd4'
original=subprocess.check_output(['git','show',base+':'+str(p.relative_to(r))],cwd=r)
try:
 p.write_bytes(original)
 with (e/'provider-baseline-final.log').open('w') as f:
  c=subprocess.run(['/home/user/sdk/flutter/bin/flutter','test','--no-pub','test/core/local_messaging_temporary_session_readonly_test.dart','-r','expanded'],cwd=a,stdout=f,stderr=subprocess.STDOUT,timeout=90)
 (e/'provider-baseline-final.exit').write_text(str(c.returncode)+'\n')
finally:p.write_bytes(final)
assert p.read_bytes()==final
(e/'provider-provenance.json').write_text(json.dumps({'baseline':base,'final_source_sha256':hashlib.sha256(final).hexdigest(),'test_sha256':hashlib.sha256((a/'test/core/local_messaging_temporary_session_readonly_test.dart').read_bytes()).hexdigest(),'source_restored':True,'exit':c.returncode},indent=2)+'\n')
print(c.returncode)
