from ui_common import UI,O
with UI() as u:
 u.open('/admin/banks')
 for kind,code,last,ledger in [('bank','R18BANK01','0001','^1110'),('wallet','R18WALLET01','0002','^1130')]:
  marker=O/(kind+'-fixture-save-clicked')
  if marker.exists():
   assert kind=='bank' and 'لا توجد حسابات بنكية' in u.g.locator('body').aria_snapshot(),'Prior save state is ambiguous'
   marker=O/'bank-corrected-keyboard-save-clicked'
  assert not marker.exists(),'Do not repeat a confirmed or ambiguous save'
  u.click('إضافة حساب بنكي' if kind=='bank' else 'إضافة محفظة')
  for label,value in [('اسم البنك' if kind=='bank' else 'اسم المحفظة','بنك اختبار معزول R18' if kind=='bank' else 'محفظة اختبار معزول R18'),('الرمز',code),('اسم الحساب','وجهة اختبار معزولة'),('الاسم بالإنجليزية','Isolated test destination'),('آخر أربعة أرقام',last)]:u.fill(label,value)
  u.pick('ربط حساب دليل الحسابات',ledger);u.snap(kind+'-ledger-selected')
  chip=u.g.get_by_role('button',name='YER',exact=True)
  if chip.count()!=1:chip=u.g.get_by_role('checkbox',name='YER',exact=True)
  assert chip.count()==1,u.g.locator('body').aria_snapshot()
  chip.click();u.g.wait_for_timeout(200);u.snap(kind+'-before-save')
  marker.write_text('single UI save clicked');u.click('حفظ');u.g.wait_for_timeout(1800);u.snap(kind+'-after-save')
  assert u.g.get_by_role('alertdialog').count()==0,'Save did not complete; do not retry'
 print('UI_ERRORS',u.errors)
