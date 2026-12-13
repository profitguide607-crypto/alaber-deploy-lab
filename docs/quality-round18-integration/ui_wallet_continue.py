from ui_common import UI,O
with UI() as u:
 u.open('/admin/banks');assert 'بنك اختبار معزول R18' in u.g.locator('body').aria_snapshot()
 assert 'لا توجد محافظ' in u.g.locator('body').aria_snapshot();u.click('إضافة محفظة')
 for label,value in [('اسم المحفظة','محفظة اختبار معزول R18'),('الرمز','R18WALLET01'),('اسم الحساب','محفظة اختبار معزولة'),('الاسم بالإنجليزية','Isolated wallet')]:u.fill(label,value)
 f=u.g.get_by_role('textbox',name='آخر أربعة أرقام',exact=True);f.click();u.g.wait_for_timeout(250);u.g.keyboard.press('Control+A');u.g.keyboard.type('5678',delay=120);u.g.wait_for_timeout(500)
 print('NUMBER_BEFORE_BLUR',f.input_value());assert f.input_value()=='5678'
 u.pick('ربط حساب دليل الحسابات','^1130');u.g.get_by_role('checkbox',name='YER',exact=True).click();u.snap('wallet-before-confirmed-save')
 marker=O/'wallet-confirmed-input-save';assert not marker.exists();marker.write_text('one UI configuration save');u.click('حفظ');u.g.wait_for_timeout(2000);text=u.snap('wallet-saved');assert 'محفظة اختبار معزول R18' in text and not u.g.get_by_role('alertdialog').count();print('ERRORS',u.errors)
