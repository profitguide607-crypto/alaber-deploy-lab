from pathlib import Path
import subprocess,zipfile,json,hashlib,re,shutil
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main')
O=Path('/home/user/round18-build-stage');O.mkdir(exist_ok=True)
HEAD=subprocess.check_output(['git','rev-parse','HEAD'],cwd=R).decode().strip()
ancestry=subprocess.check_output(['git','rev-list',HEAD],cwd=R).decode().splitlines()
rank={c:i for i,c in enumerate(ancestry)}
valid=[];skipped=[]
for folder in sorted(Path('/home/user').glob('delivery-r18-*')):
 if not folder.is_dir():continue
 for p in sorted(folder.glob('*source*.zip')):
  if not p.is_file() or p.is_symlink():continue
  candidates=re.findall(r'(?<![a-f0-9])[a-f0-9]{7,40}(?![a-f0-9])',p.stem)
  if not candidates:skipped.append({'path':str(p),'reason':'No unambiguous source commit in filename'});continue
  try: commit=subprocess.check_output(['git','rev-parse','--verify',candidates[-1]+'^{commit}'],cwd=R,stderr=subprocess.DEVNULL).decode().strip()
  except subprocess.CalledProcessError:skipped.append({'path':str(p),'reason':'Commit not locally recoverable'});continue
  if commit not in rank:skipped.append({'path':str(p),'reason':'Not ancestor of latest source'});continue
  raw=subprocess.check_output(['git','ls-tree','-r','-z',commit],cwd=R)
  tree={}
  for row in raw.split(b'\0'):
   if not row:continue
   meta,name=row.split(b'\t',1);mode,kind,oid=meta.decode().split()
   if kind!='blob':continue
   tree[name.decode()]=(mode,oid)
  try:
   with zipfile.ZipFile(p) as z:
    entries=[x for x in z.infolist() if not x.is_dir()]
    if set(x.filename for x in entries)!=set(tree):raise ValueError('archive path set differs from historical tracked source')
    for x in entries:
     b=z.read(x)
     oid=hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
     if oid!=tree[x.filename][1]:raise ValueError('archive blob does not match recoverable source: '+x.filename)
   valid.append({'path':str(p),'commit':commit,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'verified_git_blob_files':len(tree),'recoverable_from_current_git_history':True})
  except Exception as e:skipped.append({'path':str(p),'reason':str(e)})
valid.sort(key=lambda x:rank[x['commit']])
# Preserve the two newest pre-existing archives. Delete only older verified ZIP
# copies of exact tracked source; every evidence/report/data/cache stays intact.
keep=valid[:2];remove=valid[2:]
before=shutil.disk_usage(R).free
for item in remove:Path(item['path']).unlink()
audit={'authorization':'User explicitly allowed removal of unused older source copies when newer verified source exists; not an in-place source deletion.', 'latest_git_HEAD':HEAD,'free_before_bytes':before,'free_after_bytes':shutil.disk_usage(R).free,'reclaimed_archive_bytes':sum(x['bytes'] for x in remove),'kept_newest_source_archives':keep,'removed_superseded_git_recoverable_source_archives':remove,'skipped':skipped,'active_source_changed':False,'user_data_deleted':False,'historical_evidence_or_reports_deleted':False,'historical_source_versions_recoverable_from_git':True,'AI_Drive_or_uploaded_files_deleted':False}
(O/'authorized-space-cleanup.json').write_text(json.dumps(audit,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({k:v for k,v in audit.items() if k not in ['removed_superseded_git_recoverable_source_archives','kept_newest_source_archives','skipped']},indent=2))
print('Removed archives:',len(remove),'Kept:',len(keep),'Skipped:',len(skipped))
