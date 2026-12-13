import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');(O/'ui').mkdir(exist_ok=True)
ui_common.O=O
# Reuse the already isolated test profile and its approved test settings.
ui_common.P=Path('/home/user/round18-integration/browser-isolated')
# The helper validates the original profile fingerprint on close.
(O/'original-indexeddb-fingerprint.json').write_bytes(Path('/home/user/round18-integration/original-indexeddb-fingerprint.json').read_bytes())
with UI() as u:
 u.open('/cart');u.snap('sales-initial-cart')
 u.open('/admin/order-management');u.snap('sales-initial-management')
 print(json.dumps({'page_errors':u.errors,'operations':'read_only_probe'}))
