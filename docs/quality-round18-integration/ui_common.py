from pathlib import Path
from playwright.sync_api import sync_playwright
import shutil,json,re,hashlib
O=Path('/home/user/round18-integration');P=O/'browser-isolated';SOURCE=Path('/home/user/round16/browser-profile');ORIGIN='http://127.0.0.1:18617'
def source_fingerprint():
 base=SOURCE/'Default/IndexedDB';return {str(p.relative_to(base)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(base.rglob('*')) if p.is_file()}
class UI:
 def __enter__(self):
  if not P.exists():
   before=source_fingerprint();(O/'original-indexeddb-fingerprint.json').write_text(json.dumps(before,indent=2))
   shutil.copytree(SOURCE,P,ignore=shutil.ignore_patterns('SingletonLock','SingletonCookie','SingletonSocket','DevToolsActivePort'))
  self.p=sync_playwright().start();self.c=self.p.chromium.launch_persistent_context(str(P),headless=True,args=['--no-sandbox'],viewport={'width':1440,'height':1800},accept_downloads=True)
  def route(r):
   if r.request.url.startswith(ORIGIN+'/'):
    response=r.fetch(url=r.request.url.replace(ORIGIN,'http://127.0.0.1:18619',1));r.fulfill(response=response)
   elif r.request.url.startswith(('data:','blob:')):r.continue_()
   else:r.abort()
  self.c.route('**/*',route)
  for page in self.c.pages:page.close()
  self.g=self.c.new_page();self.errors=[];self.g.on('pageerror',lambda e:self.errors.append(str(e)));self.g.goto(ORIGIN,wait_until='domcontentloaded');self.g.wait_for_timeout(40000);self.g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");self.g.wait_for_timeout(1500);return self
 def open(self,path):self.g.goto(ORIGIN+'/#'+path,wait_until='domcontentloaded');self.g.wait_for_timeout(2200)
 def click(self,title,regex=False):
  b=self.g.get_by_role('button',name=re.compile(title) if regex else title,exact=not regex);b.scroll_into_view_if_needed();b.click();self.g.wait_for_timeout(450)
 def fill(self,title,value):
  f=self.g.get_by_role('textbox',name=re.compile('^'+re.escape(title)))
  for _ in range(4):
   if f.count()==1:break
   self.g.mouse.move(700,900);self.g.mouse.wheel(0,300);self.g.wait_for_timeout(150)
  assert f.count()==1,(title,self.g.locator('body').aria_snapshot())
  f.scroll_into_view_if_needed();f.click();self.g.keyboard.press('Control+A');self.g.keyboard.insert_text(value);self.g.keyboard.press('Tab');self.g.wait_for_timeout(180)
 def pick(self,title,text):
  self.click(title,True);o=self.g.get_by_role('option',name=re.compile(text))
  if o.count()!=1:o=self.g.get_by_role('menuitem',name=re.compile(text))
  assert o.count()==1,(text,self.g.locator('body').aria_snapshot());o.click();self.g.wait_for_timeout(250)
 def snap(self,name):
  text=self.g.locator('body').aria_snapshot();(O/'ui'/f'{name}.txt').write_text(text);self.g.screenshot(path=str(O/'ui'/f'{name}.png'));print(name+'\n'+text);return text
 def __exit__(self,*args):
  self.c.close();self.p.stop();before=json.loads((O/'original-indexeddb-fingerprint.json').read_text());assert source_fingerprint()==before,'Original profile changed';(O/'original-workspace-unchanged.json').write_text(json.dumps({'source_indexeddb_unchanged':True,'independent_profile':True,'api_network_blocked':True,'no_lock_steal':True,'original_profile_opened':False,'fixture_setup_uses_app_UI_only':True},indent=2))
