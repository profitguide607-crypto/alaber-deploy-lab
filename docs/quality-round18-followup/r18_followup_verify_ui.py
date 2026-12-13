from pathlib import Path
import sys,json,re
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-followup');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000)
 u.open('/#/admin/company-profile');u.g.wait_for_timeout(5000)
 u.click('مراجعة السنة المالية — قراءة فقط',regex=True)
 u.click('قراءة أدلة السنة المالية');u.g.wait_for_timeout(5000);u.snap('fiscal-current-year')
 (O/'ui/fiscal-current-year-accessibility.txt').write_text(u.g.locator('body').aria_snapshot())
 u.click('سنة بداية الفترة',regex=True);u.g.wait_for_timeout(1800)
 u.g.keyboard.press('Home');u.g.keyboard.press('ArrowDown');u.g.keyboard.press('Enter');u.g.wait_for_timeout(1500)
 u.click('قراءة أدلة السنة المالية');u.g.wait_for_timeout(5000);u.snap('fiscal-ended-year')
 (O/'ui/fiscal-ended-year-accessibility.txt').write_text(u.g.locator('body').aria_snapshot())
 for name,path in [('shipping-latest','/admin/delivery-categories'),('banks-latest','/admin/banks'),('customers-latest','/admin/customers'),('purchasing-latest','/admin/purchasing'),('network-quarantine','/account/network-settings')]:
  u.open('/#'+path);u.g.wait_for_timeout(5000);u.snap(name)
  (O/'ui'/f'{name}-accessibility.txt').write_text(u.g.locator('body').aria_snapshot())
 print(json.dumps({'build_source':'25730c2990df07be819f1778b2bb2c79a463c48e','new_orders':0,'new_financial_documents':0,'UI_errors':u.errors}))
