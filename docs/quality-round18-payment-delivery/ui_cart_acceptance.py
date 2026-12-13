import sys,json,re
from pathlib import Path
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-payment-delivery');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000);u.open('/#/cart')
 before=u.snap('cart-before-add');assert 'لا توجد بيانات للعرض' in before['text'], 'Existing cart must be inspected, not overwritten'
 u.open('/#/catalog');u.g.get_by_role('button',name=re.compile('صنف قبول المشتريات')).click();u.g.wait_for_timeout(2000)
 u.click('زيادة الكمية');u.click('تقليل الكمية')
 u.snap('product-quantity-reviewed')
 u.save_once('r18-add-existing-product-once','أضف إلى السلة')
 u.snap('product-after-cart-add')
 u.open('/#/cart');after=u.snap('cart-after-add')
 (O/'actual-cart-result.json').write_text(json.dumps({'actual_application_UI':True,'cart_added_once': 'إتمام الطلب' in after['text'],'business_order_created':False,'financial_document_created':False,'errors':u.errors,'gate_accepted':False},ensure_ascii=False,indent=2)+'\n')
