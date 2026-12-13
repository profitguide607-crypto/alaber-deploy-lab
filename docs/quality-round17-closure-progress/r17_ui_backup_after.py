from ui_common import UI
import ui_common
from pathlib import Path
import secrets,sys,os
O=Path('/home/user/round17-closure');ui_common.O=O
private=Path('/home/user/r17-private');private.mkdir(mode=0o700,exist_ok=True)
secret=private/'SQLite-backup-password.txt'
if not secret.exists():secret.write_text(secrets.token_urlsafe(27)+'\n');secret.chmod(0o600)
password=secret.read_text().strip();backup=O/'workspace-R17-after-restore.alabersqlite'
mode=sys.argv[1]
with UI() as u:
 u.g.wait_for_timeout(18000);u.open('/#/admin/local-data');u.g.wait_for_timeout(1200);u.snap('backup-after-restore-before-'+mode)
 if mode=='export':
  assert not backup.exists(),'Inspect previously downloaded backup before retrying'
  u.click('إنشاء نسخة SQLite');u.fill('كلمة المرور',password);u.fill('تأكيد كلمة المرور',password)
  # Never record dialog DOM/screenshots while password fields are present.
  with u.g.expect_download(timeout=240000) as pending:u.click('إنشاء نسخة')
  pending.value.save_as(str(backup));assert backup.stat().st_size>1000
  u.g.get_by_role('button',name='اختيار الملف والتحقق',exact=True).wait_for(timeout=60000)
  with u.g.expect_file_chooser(timeout=30000) as picked:u.click('اختيار الملف والتحقق')
  picked.value.set_files(str(backup));u.g.wait_for_timeout(10000)
  u.g.get_by_text('تم تجهيز حزمة SQLite وصورها المحلية المشفرة.',exact=False).wait_for(timeout=240000)
  u.snap('backup-export-after-restore-verified',{'download_bytes':backup.stat().st_size,'password_recorded':False})
 elif mode=='restore':
  assert backup.exists()
  with u.g.expect_file_chooser(timeout=30000) as picked:u.click('استعادة SQLite')
  picked.value.set_files(str(backup));u.g.get_by_role('textbox',name='كلمة المرور',exact=True).wait_for(timeout=30000)
  u.fill('كلمة المرور',password);u.click('فك التشفير')
  u.g.get_by_role('textbox',name='RESTORE',exact=True).wait_for(timeout=240000)
  u.snap('restore-counts-reviewed');u.fill('RESTORE','RESTORE');u.save_once('restore-exact-export','استعادة واستبدال البيانات')
  u.g.wait_for_timeout(12000);u.snap('restore-completed')
 else:raise ValueError(mode)
