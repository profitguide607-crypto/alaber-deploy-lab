from pathlib import Path
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from functools import partial
from threading import Thread
from playwright.sync_api import sync_playwright
import hashlib,json,time
O=Path('/home/user/round18-recovery');WEB=Path('/home/user/round18-analytics/ui-web-final');P=Path('/home/user/round18-integration/browser-isolated');SOURCE=Path('/home/user/round16/browser-profile/Default/IndexedDB');ORIGIN='http://127.0.0.1:18617';STATIC='http://127.0.0.1:18626'
def fp():return {str(p.relative_to(SOURCE)):hashlib.sha256(p.read_bytes()).hexdigest() for p in SOURCE.rglob('*') if p.is_file()}
before=fp()
class H(SimpleHTTPRequestHandler):
 def end_headers(self):
  self.send_header('Cross-Origin-Opener-Policy','same-origin');self.send_header('Cross-Origin-Embedder-Policy','require-corp');self.send_header('Cache-Control','no-store');super().end_headers()
 def log_message(self,*a):pass
H.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
s=ThreadingHTTPServer(('127.0.0.1',18626),partial(H,directory=str(WEB)));Thread(target=s.serve_forever,daemon=True).start()
r={'read_only_observation':True,'business_operations':0,'no_credentials':True,'events':[]}
js='''(()=>{const events=window.__openEvents=[];const note=(k,v)=>{if(events.length<150)events.push({ms:Math.round(performance.now()),kind:k,value:v});};
const open=IDBFactory.prototype.open;IDBFactory.prototype.open=function(...args){note('idb.open',String(args[0]));const q=open.apply(this,args);for(const t of ['success','error','blocked','upgradeneeded'])q.addEventListener(t,()=>note('idb.'+t,t==='error'?q.error?.name:''));return q;};
const tx=IDBDatabase.prototype.transaction;IDBDatabase.prototype.transaction=function(...args){note('idb.transaction',String(args[1]));const t=tx.apply(this,args);for(const e of ['complete','abort','error'])t.addEventListener(e,()=>note('tx.'+e,t.error?.name||''));return t;};
const cursor=IDBObjectStore.prototype.openCursor;IDBObjectStore.prototype.openCursor=function(...args){note('cursor',this.name);const q=cursor.apply(this,args);q.addEventListener('success',()=>note('cursor.result',q.result?'row':'end'));q.addEventListener('error',()=>note('cursor.error',q.error?.name));return q;};
const fetch=window.fetch;window.fetch=async function(...args){const u=String(args[0]?.url||args[0]);const wasm=u.includes('sqlite3.wasm');if(wasm)note('wasm.fetch','start');try{const r=await fetch.apply(this,args);if(wasm)note('wasm.response',String(r.status));return r;}catch(e){if(wasm)note('wasm.error',e.name);throw e;}};
})();'''
try:
 with sync_playwright() as p:
  c=p.chromium.launch_persistent_context(str(P),headless=True,args=['--no-sandbox'],service_workers='block',viewport={'width':1200,'height':900})
  c.add_init_script(js)
  def route(q):
   if q.request.url.startswith(ORIGIN+'/'):q.fulfill(response=q.fetch(url=q.request.url.replace(ORIGIN,STATIC,1)))
   elif q.request.url.startswith(('data:','blob:')):q.continue_()
   else:q.abort()
  c.route('**/*',route)
  for page in c.pages:page.close()
  page=c.new_page();errors=[];page.on('pageerror',lambda e:errors.append(str(e).split('\n')[0][:140]))
  page.goto(ORIGIN+'/#/sign-in',wait_until='domcontentloaded');page.wait_for_timeout(8000)
  page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
  for _ in range(19):
   page.wait_for_timeout(5000)
   if page.get_by_role('button',name='تسجيل الدخول',exact=True).count():break
  r['events']=page.evaluate('window.__openEvents');r['locks']=page.evaluate('async()=>{const l=await navigator.locks.query();return {held:l.held.map(x=>x.name),pending:l.pending.map(x=>x.name)}}')
  r['safe_error_visible']=page.get_by_text('تجاوز فتح مساحة العمل المهلة الآمنة',exact=False).count()>0
  r['errors']=errors;r['snapshot']=page.locator('body').aria_snapshot();r['storage_estimate']=page.evaluate('async()=>{const s=await navigator.storage.estimate();return {usage:s.usage,quota:s.quota}}')
  c.close()
finally:
 s.shutdown();s.server_close();r['original_indexeddb_unchanged']=before==fp();(O/'open-observation.json').write_text(json.dumps(r,ensure_ascii=False,indent=2)+'\n');print(json.dumps(r,ensure_ascii=False,indent=2))
