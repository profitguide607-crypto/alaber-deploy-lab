from ui_common import UI
with UI() as u:
 u.g.wait_for_timeout(15000);u.open('/admin/banks');u.snap('startup-before-settings-writes');print('ERRORS',u.errors)
