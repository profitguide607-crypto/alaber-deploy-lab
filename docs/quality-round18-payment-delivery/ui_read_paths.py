import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-payment-delivery');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000);u.g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
 for route,name in [('/#/catalog','store-ready'),('/#/cart','cart-ready'),('/#/orders','orders-ready'),('/#/admin/order-approvals','approvals-ready')]:
  u.open(route);u.snap(name)
