from pathlib import Path
from playwright.sync_api import sync_playwright
import json,hashlib
O=Path('/home/user/round18-recovery');P=Path('/home/user/round18-integration/browser-isolated');S=Path('/home/user/round16/browser-profile/Default/IndexedDB')
def fp():return {str(p.relative_to(S)):hashlib.sha256(p.read_bytes()).hexdigest() for p in S.rglob('*') if p.is_file()}
before=fp()
js='''async()=>{
const names=(await indexedDB.databases()).map(d=>d.name);if(!names.includes('alaber_read_cache'))throw Error('existing_database_required');
return await navigator.locks.request('alaber_read_cache:single-owner:v1',{mode:'exclusive',ifAvailable:true},async lock=>{
if(!lock)throw Error('workspace_in_use');
const db=await new Promise((ok,bad)=>{const q=indexedDB.open('alaber_read_cache',1);q.onsuccess=()=>ok(q.result);q.onerror=()=>bad(Error(q.error.name));q.onblocked=()=>bad(Error('blocked'));q.onupgradeneeded=()=>{q.transaction.abort();bad(Error('schema_change_forbidden'));};});
try{const start=performance.now();const tx=db.transaction(['files','blocks'],'readonly');const request=q=>new Promise((ok,bad)=>{q.onsuccess=()=>ok(q.result);q.onerror=()=>bad(Error(q.error.name));});
const [files,count,keys,blocks]=await Promise.all([request(tx.objectStore('files').getAll()),request(tx.objectStore('blocks').count()),request(tx.objectStore('blocks').getAllKeys()),request(tx.objectStore('blocks').getAll())]);
return {duration_ms:Math.round(performance.now()-start),block_count:count,key_count:keys.length,block_read_count:blocks.length,encoded_block_bytes:blocks.reduce((s,b)=>s+(b.byteLength||b.size||0),0),file_lengths:files.map(f=>f.length),file_count:files.length,readonly:true,no_sqlite_connection_created:true};
}finally{db.close();}});
}'''
with sync_playwright() as p:
 c=p.chromium.launch_persistent_context(str(P),headless=True,args=['--no-sandbox'],service_workers='block')
 for page in c.pages:page.close()
 page=c.new_page();page.route('**/*',lambda r:r.fulfill(status=200,content_type='text/html',body='<html><body>Read-only storage metrics</body></html>'))
 page.goto('http://127.0.0.1:18617/storage-metrics');result=page.evaluate(js);c.close()
result['original_profile_unchanged']=before==fp();(O/'storage-metrics.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2))
