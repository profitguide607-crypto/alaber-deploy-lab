from pathlib import Path
from playwright.sync_api import sync_playwright
import json,re
O=Path('/home/user/round16-supplier-link');(O/'ui').mkdir(exist_ok=True)
class UI:
 def __enter__(self):
  self.p=sync_playwright().start();self.c=self.p.chromium.launch_persistent_context('/home/user/round16/browser-profile',headless=True,args=['--no-sandbox'],viewport={'width':1366,'height':1900},accept_downloads=True);self.c.grant_permissions(['clipboard-read','clipboard-write'],origin='http://127.0.0.1:18617');self.c.route('**/*',lambda r:r.continue_() if r.request.url.startswith(('http://127.0.0.1:18617/','http://127.0.0.1:18616/','blob:','data:')) else r.abort())
  for page in self.c.pages:page.close()
  self.g=self.c.new_page();self.errors=[];self.g.on('pageerror',lambda e:self.errors.append(str(e)));self.open('/');return self
 def open(self,path):
  self.g.goto('http://127.0.0.1:18617/'+path.lstrip('/'),wait_until='domcontentloaded');self.g.wait_for_timeout(6000);self.g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");self.g.wait_for_timeout(300)
 def click(self,title,regex=False):
  b=self.g.get_by_role('button',name=re.compile(title) if regex else title,exact=not regex);b.scroll_into_view_if_needed();b.click();self.g.wait_for_timeout(500)
 def fill(self,label,value,regex=False):
  f=self.g.get_by_role('textbox',name=re.compile(label) if regex else label,exact=not regex);f.scroll_into_view_if_needed();f.click();self.g.keyboard.press('Control+A');self.g.keyboard.insert_text(value);self.g.keyboard.press('Tab');self.g.wait_for_timeout(100)
 def pick(self,title,text=None,steps=0,regex=True):
  self.click(title,regex)
  if text is not None:
   o=self.g.get_by_role('option',name=re.compile(text));
   if o.count()==1:o.click();self.g.wait_for_timeout(200);return
   t=self.g.get_by_text(text,exact=True)
   if t.count()==1:t.click();self.g.wait_for_timeout(200);return
   raise AssertionError('Option not found: '+text+'; '+self.g.inner_text('body'))
  for _ in range(abs(steps)):self.g.keyboard.press('ArrowDown' if steps>0 else 'ArrowUp')
  self.g.keyboard.press('Enter');self.g.wait_for_timeout(250)
 def snap(self,name,extra=None):
  self.g.screenshot(path=str(O/'ui'/(name+'.png')));data={'text':self.g.inner_text('body'),'buttons':self.g.get_by_role('button').all_text_contents(),'textboxes':self.g.get_by_role('textbox').evaluate_all('(nodes)=>nodes.map(n=>({label:n.getAttribute("aria-label"),value:n.value}))'),'errors':self.errors,**(extra or {})};(O/'ui'/(name+'.json')).write_text(json.dumps(data,ensure_ascii=False,indent=2));print(json.dumps(data,ensure_ascii=False,indent=2));return data
 def save_once(self,name,button):
  marker=O/(name+'-save-clicked');assert not marker.exists(),'Inspect earlier attempted save before retry';marker.write_text('one UI click requested');self.click(button);self.g.wait_for_timeout(700)
 def __exit__(self,*args):self.c.close();self.p.stop()
