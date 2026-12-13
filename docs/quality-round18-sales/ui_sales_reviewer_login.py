import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/sign-in');u.snap('sales-reviewer-login-empty')
 secret=json.loads(Path('/home/user/r18-isolated-reviewer-secret.json').read_text())
 u.fill('اسم المستخدم',secret['email']);u.fill('كلمة المرور',secret['password'])
 u.click('تسجيل الدخول');u.g.wait_for_timeout(4500)
 # Snapshot only after leaving password entry; credentials never in evidence.
 assert u.g.get_by_role('textbox',name='كلمة المرور',exact=True).count()==0,'Login not completed; do not expose form'
 u.open('/admin/order-management');u.snap('sales-independent-reviewer-order')
 u.click('الضمان والمرتجعات');u.snap('sales-independent-refund-actions')
 print(json.dumps({'page_errors':u.errors,'isolated':True,'credentials_logged':False}))
