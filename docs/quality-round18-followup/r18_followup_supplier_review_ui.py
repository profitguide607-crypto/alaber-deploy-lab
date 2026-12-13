from pathlib import Path
import sys,json,re
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-followup');ui_common.O=O
ids=['PI-1793723974371000','PI-1793732559981000','PI-1793733724586000']
with UI() as u:
 u.g.wait_for_timeout(30000)
 for invoice in ids:
  u.open('/#/admin/purchasing/invoice/'+invoice);u.g.wait_for_timeout(4000)
  monetary=u.g.get_by_role('button',name=re.compile('القيمة الدفترية وسداد ذمة المورد'))
  if monetary.count()==1:
   monetary.click();u.g.wait_for_timeout(1500)
  correction=u.g.get_by_role('button',name=re.compile('مراجعة فرق السداد التاريخي بعد إعادة التقييم'))
  if correction.count()==1:
   correction.click();u.g.wait_for_timeout(1000)
   u.fill('سبب مراجعة فرق السداد التاريخي','مراجعة إعادة تصنيف فرق السداد التاريخي المرتبط بالفاتورة دون تكرار السداد')
   u.click('معاينة إعادة التصنيف التاريخي');u.g.wait_for_timeout(3000)
  u.snap('supplier-fx-preview-'+invoice)
  (O/'ui'/('supplier-fx-preview-'+invoice+'-accessibility.txt')).write_text(u.g.locator('body').aria_snapshot())
  nodes=u.g.get_by_role('textbox').evaluate_all('(nodes)=>nodes.map(n=>({tag:n.tagName,outer:n.outerHTML,text:n.textContent,value:n.value}))')
  (O/'ui'/('supplier-fx-preview-'+invoice+'-textnodes.json')).write_text(json.dumps(nodes,ensure_ascii=False,indent=2))
 print(json.dumps({'financial_writes':0,'orders_created':0,'errors':u.errors}))
