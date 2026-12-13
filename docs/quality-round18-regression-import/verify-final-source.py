from pathlib import Path
import subprocess, json, re, shutil, hashlib
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main'); O=Path('/home/user/round18-completion-attempt')
previous=json.loads((O/'verification-checks.json').read_text())
files=previous['test_files']+[
 'test/features/catalog/r18_batch_identity_readonly_test.dart',
 'test/features/catalog/r18_import_exchange_readonly_test.dart',
 'test/features/catalog/r18_import_panel_readonly_test.dart',
]
assert len(files)==35 and len(set(files))==35
assert shutil.disk_usage(R).free>220*1024*1024, 'Insufficient space; do not blindly retry'
flutter='/home/user/sdk/flutter/bin/flutter'
def run(cmd,cwd,name):
 with (O/name).open('w') as f: subprocess.run(cmd,cwd=cwd,stdout=f,stderr=subprocess.STDOUT,check=True)
run([flutter,'analyze','--no-pub'],R/'app','analyze-final-source.txt')
run(['./node_modules/.bin/tsc','--noEmit','--incremental','false'],R/'server','typescript-final-source.txt')
run([flutter,'test','--no-pub','--concurrency=1','--reporter=expanded',f'--dart-define=R18_FONT_DIR={R}/docs/quality-round18-metadata/typography',f'--dart-define=R18_PROOF_DIR={O}/typography',*files],R/'app','combined-followups-final-source.txt')
text=(O/'combined-followups-final-source.txt').read_text()
m=re.search(r'\+(\d+): All tests passed!',text); assert m and int(m[1])==757, 'Unexpected actual final suite count'
run(['python3','scripts/check-line-limits.py'],R,'line-limits-final-source.txt')
run(['python3','scripts/check-indexeddb-vfs-source.py'],R,'vfs-final-source.txt')
run(['node','scripts/check-clean-product-source.mjs'],R,'clean-product-final-source.txt')
subprocess.run(['git','diff','--check'],cwd=R,check=True)
status=subprocess.check_output(['git','status','--porcelain'],cwd=R).decode().splitlines()
baseline='49814015e214773d144b1190236c294a9cc16fbc'
changed=sorted(set([s[3:] for s in status]+subprocess.check_output(['git','diff','--name-only',baseline,'HEAD'],cwd=R).decode().splitlines()))
assert all(p.startswith(('app/lib/features/catalog/','app/test/features/catalog/')) for p in changed)
assert all(len((R/p).read_text().splitlines())<500 for p in changed)
protected=[]
for name in subprocess.check_output(['git','ls-files'],cwd=R).decode().splitlines():
 if name in changed: continue
 p=R/name
 actual=p.read_bytes(); original=subprocess.check_output(['git','show',f'{baseline}:{name}'],cwd=R)
 assert actual==original, name
 protected.append({'path':name,'sha256':hashlib.sha256(actual).hexdigest()})
(O/'protected-files-final-source.json').write_text(json.dumps(protected,indent=2)+'\n')
result={'initial_HEAD':'49814015e214773d144b1190236c294a9cc16fbc','previous_execution_source':'49b6e3ba86486fb5d386c0ae0455d45bf1198b76','test_files':files,'combined_cases':int(m[1]),'retained_final_source_cases':702,'new_followup_cases':55,'new_distribution':{'batch_and_identity':30,'variant_exchange_and_batch_edges':20,'disabled_panel_and_invalid_company':5},'regression_complete_on_changed_source':True,'dart_analysis_exit':0,'typescript_no_emit_exit':0,'source_files_changed_or_added':len(changed),'changed_files':changed,'max_changed_source_lines':max(len((R/p).read_text().splitlines()) for p in changed),'protected_files_verified':len(protected),'accepted':15,'total_gates':38,'G3_closed':False,'release_allowed':False,'all_R18_closed':False,'db_opened':False,'server_started':False,'financial_API_executed':False,'real_inventory_or_financial_operations':0,'permissions_changed':False,'passwords_changed':False,'migrations_changed':False,'application_built_or_deployed':False,'free_after_final_tests_bytes':shutil.disk_usage(R).free}
(O/'verification-final-followups.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k:v for k,v in result.items() if k not in ['test_files','changed_files']},indent=2));print('\n'.join(text.splitlines()[-3:]))
