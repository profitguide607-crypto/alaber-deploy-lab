import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/admin/settlements');t=u.snap('sales-paid-confirmed-no-repeat');assert u.g.get_by_role('button',name='تسجيل تحصيل',exact=True).count()==0
 u.open('/orders');u.click('الطلب ORD-0001 shipped · 225 YER');u.snap('sales-customer-order-detail')
 print('ORDER_URL='+u.g.url)
 (O/'order-url.txt').write_text(u.g.url)
 print(json.dumps({'page_errors':u.errors,'settlement_not_repeated':True}))
