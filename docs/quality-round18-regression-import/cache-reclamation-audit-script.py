from pathlib import Path
import subprocess,hashlib,json,shutil
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');O=Path('/home/user/round18-completion-attempt');O.mkdir(exist_ok=True)
rows=subprocess.check_output(['ps','-eo','pid=,comm=,args=']).decode().splitlines()
active=[]
for line in rows:
 parts=line.strip().split(None,2)
 if len(parts)>1 and (parts[1].startswith('dart') or parts[1]=='flutter_tester'):
  if '<defunct>' not in line:active.append(line)
assert not active, 'Active Dart/compiler processes: '+repr(active)
tracked=set(subprocess.check_output(['git','ls-files'],cwd=R).decode().splitlines())
candidates=[]
# Only exact generated compiler artifacts; never app/build/web, APKs, source,
# backups, SQLite, lock files, previous deliveries, or unrelated /tmp/alaber data.
for p in (R/'app/.dart_tool/flutter_build').glob('*/*'):
 if p.is_file() and p.name in {'app.dill','main.dart.js','app.so'}:candidates.append(p)
for pattern in ['flutter_tools.*/flutter_test_compiler.*/output.dill','flutter_tools.*/flutter_test_listener.*/listener.dart.dill']:
 candidates += list(Path('/tmp').glob(pattern))
files={};before=shutil.disk_usage(R).free
for p in candidates:
 assert not p.is_symlink() and p.is_file()
 if p.is_relative_to(R): assert str(p.relative_to(R)) not in tracked
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b)
 files[str(p)]={'bytes':p.stat().st_size,'sha256':h.hexdigest()}
for p in candidates:p.unlink()
result={'classification':'inactive_generated_compiler_artifacts_exact_filename_whitelist','process_check_includes_dart_named_threads':True,'free_before_bytes':before,'free_after_bytes':shutil.disk_usage(R).free,'removed_bytes':sum(x['bytes'] for x in files.values()),'files':files,'user_data_deleted':False,'source_deleted':False,'final_web_APK_artifacts_deleted':False,'previous_deliveries_deleted':False,'evidence_deleted':False,'lockfiles_deleted':False}
(O/'compiler-cache-reclamation.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k:v for k,v in result.items() if k!='files'},indent=2))
