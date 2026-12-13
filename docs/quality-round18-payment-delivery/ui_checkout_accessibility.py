import sys,json,re
from pathlib import Path
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-payment-delivery');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000);u.open('/#/cart');u.g.wait_for_timeout(12000)
 (O/'ui'/'checkout-accessibility.txt').write_text(u.g.locator('body').aria_snapshot())
 buttons=u.g.get_by_role('button',name=re.compile('الرسوم'))
 result={'delivery_accessible_matches':buttons.count(),'new_orders_created':0,'new_financial_documents_created':0,'gate_accepted':False}
 if buttons.count()==1 and buttons.is_enabled():
  buttons.click();u.g.wait_for_timeout(700);u.snap('delivery-options-accessible')
  result['delivery_options']=u.g.get_by_role('option').all_text_contents()
  u.g.keyboard.press('Escape')
 for label,name in [('تحويل بنكي','bank'),('محفظة','wallet'),('عند الاستلام','cash')]:
  b=u.g.get_by_role('button',name=label,exact=True)
  if b.count()==1 and b.is_enabled():
   b.click();u.g.wait_for_timeout(1000);u.snap(name+'-checkout-inspected')
  result[name+'_enabled']=b.count()==1 and b.is_enabled()
 result['errors']=u.errors
 (O/'checkout-readonly-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(result,ensure_ascii=False,indent=2))
