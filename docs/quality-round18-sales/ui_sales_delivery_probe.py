import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/orders');u.click('الطلب ORD-0001 shipped · 225 YER')
 u.click('تتبع الطلب والاستلام');u.snap('sales-tracking-before-receipt')
 print(json.dumps({'page_errors':u.errors,'current_url':u.g.url}))
