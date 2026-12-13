from ui_common import UI
with UI() as u:
 u.open('/admin/banks');u.snap('banks-baseline')
 u.open('/admin/customers');u.snap('customer-baseline')
 u.open('/cart');u.snap('cart-baseline')
