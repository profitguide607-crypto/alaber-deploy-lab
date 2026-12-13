from ui_common import UI,O
with UI() as u:
 u.open('/admin/banks')
 for kind,code,last,ledger in [('bank','R18BANK01','1234','^1110'),('wallet','R18WALLET01','5678','^1130')]:
  marker=O/(kind+'-verified-keyevent-save');assert not marker.exists()
  baseline=u.g.locator('body').aria_snapshot();assert ('لا توجد حسابات بنكية' if kind=='bank' else 'لا توجد محافظ') in baseline
  u.click('إضافة حساب بنكي' if kind=='bank' else 'إضافة محفظة')
  for label,value in [('اسم البنك' if kind=='bank' else 'اسم المحفظة','بنك اختبار معزول R18' if kind=='bank' else 'محفظة اختبار معزول R18'),('الرمز',code),('اسم الحساب','وجهة اختبار معزولة'),('الاسم بالإنجليزية','Isolated test destination')]:u.fill(label,value)
  f=u.g.get_by_role('textbox',name='آخر أربعة أرقام',exact=True);f.click();u.g.keyboard.type(last,delay=70);u.g.keyboard.press('Tab')
  assert f.input_value()==last,'Numeric controller input did not reach live field'
  u.pick('ربط حساب دليل الحسابات',ledger);u.g.get_by_role('checkbox',name='YER',exact=True).click()
  marker.write_text('one save with nonempty validated UI fields');u.click('حفظ');u.g.wait_for_timeout(1800);text=u.snap(kind+'-saved')
  assert u.g.get_by_role('alertdialog').count()==0,'Save not confirmed'
  assert ('بنك اختبار معزول R18' if kind=='bank' else 'محفظة اختبار معزول R18') in text
 print('UI_ERRORS',u.errors)
