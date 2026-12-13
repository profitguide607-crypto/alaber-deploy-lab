from ui_common import UI
import ui_common
from pathlib import Path
import json,re,sys
O=Path('/home/user/round17-closure');(O/'ui').mkdir(exist_ok=True);ui_common.O=O
mode=sys.argv[1]
with UI() as u:
 u.g.wait_for_timeout(18000)
 if mode=='invoice':
  u.open('/#/admin/purchasing/invoice/new');u.g.wait_for_timeout(1200)
  u.click('بحث المورد');u.click('^مورد اختبار دورة العملات R16',True)
  u.click('بحث المخزن');u.click('^المستودع الرئيسي',True)
  u.pick('^العملة',steps=-1);u.fill('^سعر الصرف','12',True)
  u.fill('مرجع المورد (اختياري)','R17-RETURN-LIABILITY-CYCLE-01')
  u.click('بحث الصنف');u.click('^صنف قبول المشتريات والعملات R16',True)
  u.fill('الكمية','6');u.fill('تكلفة الوحدة','1');d=u.snap('new-invoice-preview')
  assert 'USD' in d['text']
  assert u.g.get_by_role('button',name='ترحيل الفاتورة',exact=True).is_enabled()
  u.save_once('new-cycle-invoice','ترحيل الفاتورة');d=u.snap('new-invoice-posted')
  assert 'تم الترحيل PI-' in d['text'];(O/'cycle-invoice-id.txt').write_text(re.search(r'PI-\d+',d['text'])[0]);sys.exit(0)
 invoice=(O/'cycle-invoice-id.txt').read_text()
 if mode in ['before','partial','revalued','revalued-final']:
  u.open('/#/admin/purchasing/returns/'+invoice);u.g.wait_for_timeout(1500)
  u.fill('الكمية','2' if mode=='partial' else '1')
  d=u.snap(mode+'-return-preview',{'invoice_id':invoice})
  assert u.g.get_by_role('button',name='ترحيل المردود',exact=True).is_enabled(),'No valid return preview; do not force'
  u.save_once(mode+'-return','ترحيل المردود');d=u.snap(mode+'-return-posted')
  assert 'تم الترحيل PR-' in d['text'];sys.exit(0)
 if mode=='revalue':
  for title in ['حسابي','الإدارة والإعدادات','العملات وأسعار الصرف']:u.click(title)
  u.fill('USD — دولار أمريكي','14');u.click('حفظ معدل USD');u.snap('USD-14-rate-approved')
 u.open('/#/admin/purchasing/invoice/'+invoice);u.g.wait_for_timeout(1500)
 u.click('^القيمة الدفترية وسداد ذمة المورد',True)
 if mode=='pay':
  u.fill('^المبلغ من ذمة المورد','1',True);u.pick('^حساب الدفع',steps=0)
  u.fill('^السعر المعتمد','12',True)
 elif mode=='revalue':
  u.pick('^نوع العملية',steps=2);u.fill('^السعر المعتمد','14',True)
 else:raise ValueError(mode)
 u.fill('سبب السداد أو إعادة التقييم','اختبار '+mode+' ضمن دورة مردود محاسبية من الواجهة مع بقاء جميع الأصول التاريخية')
 u.click('معاينة القيد والأرصدة');u.snap(mode+'-monetary-preview')
 assert u.g.get_by_role('button',name='اعتماد القيد المعاين',exact=True).count()==1,'Preview blocked; do not force'
 u.save_once(mode+'-monetary','اعتماد القيد المعاين');u.snap(mode+'-monetary-posted')
