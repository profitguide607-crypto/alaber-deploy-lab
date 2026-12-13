import sys,json,re
from pathlib import Path
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-payment-delivery');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000);u.open('/#/catalog');u.snap('store-before-product')
 card=u.g.get_by_role('button',name=re.compile('صنف قبول المشتريات'))
 assert card.count()==1, 'Ambiguous product hit target; no write attempted'
 card.click();u.g.wait_for_timeout(3000);u.snap('product-ready')
