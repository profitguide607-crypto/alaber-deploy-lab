from ui_common import UI
with UI() as u:
 u.open('/admin/banks');u.click('إضافة حساب بنكي');u.snap('bank-create-dialog')
