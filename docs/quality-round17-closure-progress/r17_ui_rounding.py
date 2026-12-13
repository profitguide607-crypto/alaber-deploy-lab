from ui_common import UI
import ui_common
from pathlib import Path
import sys,re
O=Path('/home/user/round17-closure');ui_common.O=O
mode=sys.argv[1]
with UI() as u:
 u.g.wait_for_timeout(18000)
 if mode=='invoice':
  u.open('/#/admin/purchasing/invoice/new');u.g.wait_for_timeout(1200)
  u.click('بحث المورد');u.click('^مورد اختبار دورة العملات R16',True)
  u.click('بحث المخزن');u.click('^المستودع الرئيسي',True);u.pick('^العملة',steps=-1)
  u.fill('^سعر الصرف','14',True);u.fill('مرجع المورد (اختياري)','R17-NONZERO-INDEPENDENT-ROUNDING-01')
  u.click('بحث الصنف');u.click('^صنف قبول المشتريات والعملات R16',True)
  u.fill('الكمية','1');u.fill('تكلفة الوحدة','0.10');u.fill('ضريبة مدخلات %','20')
  d=u.snap('rounding-invoice-preview');assert 'USD' in d['text']
  assert u.g.get_by_role('button',name='ترحيل الفاتورة',exact=True).is_enabled()
  u.save_once('rounding-invoice','ترحيل الفاتورة');d=u.snap('rounding-invoice-posted');assert 'تم الترحيل PI-' in d['text']
  (O/'rounding-invoice-id.txt').write_text(re.search(r'PI-\d+',d['text'])[0])
 else:
  invoice=(O/'rounding-invoice-id.txt').read_text();u.open('/#/admin/purchasing/returns/'+invoice);u.g.wait_for_timeout(1500)
  d=u.snap('rounding-return-preview');assert u.g.get_by_role('button',name='ترحيل المردود',exact=True).is_enabled()
  u.save_once('rounding-return','ترحيل المردود');d=u.snap('rounding-return-posted');assert 'تم الترحيل PR-' in d['text']
