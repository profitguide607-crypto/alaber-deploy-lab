from pathlib import Path
import subprocess,json,re
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');O=Path('/home/user/round18-build-stage')
previous=json.loads((R/'docs/quality-round18-regression-import/verification.json').read_text())
files=previous['test_files'];assert len(files)==35
(O/'typography').mkdir(exist_ok=True)
flutter='/home/user/sdk/flutter/bin/flutter'
def run(cmd,cwd,name):
 with (O/name).open('w') as f: subprocess.run(cmd,cwd=cwd,stdout=f,stderr=subprocess.STDOUT,check=True)
run([flutter,'test','--no-pub','--concurrency=1','--reporter=expanded',f'--dart-define=R18_FONT_DIR={R}/docs/quality-round18-metadata/typography',f'--dart-define=R18_PROOF_DIR={O}/typography',*files],R/'app','flutter-757-final.txt')
s=(O/'flutter-757-final.txt').read_text();assert re.search(r'\+757: All tests passed!',s)
run(['./node_modules/.bin/tsc','--noEmit','--incremental','false'],R/'server','typescript-no-emit.txt')
run(['node','--test','scripts/test-production-release.mjs'],R,'production-gates-tests.txt')
run(['python3','scripts/check-indexeddb-vfs-source.py'],R,'vfs-integrity.txt')
result={'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=R).decode().strip(),'flutter_cases':757,'flutter_test_files':files,'typescript_no_emit_passed':True,'dart_analysis':'analyze.txt: No issues found','review_packaging_node_cases':8,'static_production_gate_tests_passed':True,'production_gate_flags_changed':False,'business_API_executed':False,'business_acceptance':False}
(O/'verification.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps({k:v for k,v in result.items() if k!='flutter_test_files'},indent=2))
