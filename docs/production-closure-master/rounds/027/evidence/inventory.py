from pathlib import Path
from collections import defaultdict,Counter
import subprocess,json,re,hashlib
r=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');e=Path('/home/user/closure027/evidence')
paths=[r/f for f in subprocess.check_output(['git','ls-files','app/lib','server/src'],cwd=r,text=True).splitlines() if Path(f).suffix in ('.dart','.ts')]; full=defaultdict(list); blocks=defaultdict(list); routes=[]; copy=[]
for p in paths:
 t=p.read_text();f=str(p.relative_to(r));full[hashlib.sha256(t.encode()).hexdigest()].append(f)
 lines=[(i,x.strip()) for i,x in enumerate(t.splitlines(),1) if x.strip() and not x.lstrip().startswith(('//','*','/*'))]
 for n in range(len(lines)-19):
  b=lines[n:n+20];s='\n'.join(x for _,x in b)
  if len(s)>500:blocks[hashlib.sha256(s.encode()).hexdigest()].append((f,b[0][0]))
 for i,l in lines:
  if re.search(r'(GoRoute\(|context\.(?:go|push)\(|part |MethodChannel\()',l):routes.append((f,i))
  if re.search(r'لا\s+تغي[ّ\u064a]*ر\s+الصلاحيات|does not change permissions',l,re.I):copy.append((f,i))
pairs=Counter(tuple(sorted({f for f,_ in v})) for v in blocks.values() if len({f for f,_ in v})>1)
out={'files':len(paths),'exact_duplicate_entire_files':[v for v in full.values() if len(v)>1],'exact_cross_file_20_line_windows':sum(pairs.values()),'candidate_file_groups':[{'files':k,'overlapping_windows':v} for k,v in pairs.most_common()], 'dynamic_reference_markers':len(routes),'phrase_candidate_paths':copy,'limitations':'Heuristic only: exact trimmed lines, overlapping windows, not semantic duplication; Flutter routes, part files and channels cannot be inferred dead; source text match is not rendered proof. No deletes.'}
(e/'inventory.json').write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n');print(json.dumps({k:v for k,v in out.items() if k!='candidate_file_groups'},ensure_ascii=False))
