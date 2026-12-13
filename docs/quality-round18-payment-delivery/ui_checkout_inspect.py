import sys,json,re
from pathlib import Path
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-payment-delivery');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000);u.open('/#/cart');u.g.wait_for_timeout(12000)
 u.snap('checkout-reopened')
 u.click('الرسوم من إدارة الشحن وتُضاف مرة واحدة إلى الإجمالي.')
 u.snap('delivery-category-options')
 u.g.keyboard.press('Escape');u.g.wait_for_timeout(300)
 u.click('تحويل بنكي');u.snap('bank-transfer-checkout')
 u.g.get_by_role('button',name='تأكيد الطلب',exact=True).scroll_into_view_if_needed();u.snap('bank-checkout-bottom')
 u.click('محفظة');u.snap('wallet-transfer-checkout')
 u.click('عند الاستلام')
 u.g.get_by_role('button',name='تأكيد الطلب',exact=True).scroll_into_view_if_needed();u.snap('cash-checkout-bottom')
