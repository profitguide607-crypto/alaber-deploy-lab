from ui_common import UI,O
import base64,json
icon=O/'isolated-icon.png';icon.write_bytes(base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII='))
result={'scope':'isolated_cloned_full_application','new_orders':0,'new_receipts':0,'new_journals':0,'real_collection_proven':False}
def save(u,key):
 marker=O/(key+'-save');assert not marker.exists(),'Inspect previous save; do not repeat';marker.write_text('one configuration save from UI');u.click('حفظ');u.g.wait_for_timeout(1800);assert not u.g.get_by_role('alertdialog').count(),u.snap(key+'-save-failure')
with UI() as u:
 u.open('/admin/banks')
 for kind,label in [('bank','بنك'),('wallet','محفظة')]:
  u.click('^'+label+' اختبار معزول R18',True);u.g.wait_for_timeout(700);u.snap(kind+'-profile-before-edit')
  u.fill('اسم البنك أو المحفظة',label+' معزول معدّل R18')
  switch=u.g.get_by_role('switch',name='نشر حساب الشركة للتحويل',exact=True)
  if switch.count()!=1:switch=u.g.get_by_role('checkbox',name='نشر حساب الشركة للتحويل',exact=True)
  switch.click();u.g.wait_for_timeout(300)
  u.fill('رقم حساب الشركة المستفيد','ISOLATED-'+kind.upper()+'-ACCOUNT-01');u.fill('اسم صاحب حساب الشركة','شركة اختبار معزولة فقط');u.fill('تعليمات التحويل','تعليمات اختبار '+label+' فقط؛ ليست بيانات تحويل حقيقية');u.fill('عنوان حقل مرجع التحويل الإلزامي','مرجع '+label+' المعزول')
  with u.g.expect_file_chooser() as chooser:u.click('اختيار الأيقونة')
  chooser.value.set_files(str(icon));u.g.wait_for_timeout(600);u.snap(kind+'-profile-with-icon');save(u,kind+'-profile-published');u.snap(kind+'-profile-saved')
  u.click('إضافة طريقة دفع')
  if kind=='wallet':u.pick('نوع التحويل','تحويل محفظة')
  u.pick('الوجهة',label+' معزول معدّل R18');u.pick('العملة','YER');u.fill('الاسم الظاهر','R18 '+label+' معزول');u.fill('التعليمات','تعليمات طريقة اختبار معزولة');save(u,kind+'-method');u.snap(kind+'-method-saved')
 u.open('/admin/delivery-categories');u.click('فئة جديدة');u.fill('اسم الفئة','توصيل اختبار معزول R18');u.pick('العملة','YER')
 fee=u.g.get_by_role('textbox',name='مبلغ التوصيل (YER)',exact=True);fee.click();u.g.keyboard.type('15',delay=90);u.g.wait_for_timeout(150);assert fee.input_value()=='15';save(u,'shipping-created');u.snap('shipping-saved')
 u.open('/cart');u.pick('فئة التوصيل المعتمدة','توصيل اختبار معزول R18');u.snap('cart-shipping-initial')
 for kind,label in [('bank','بنك'),('wallet','محفظة')]:
  u.click('تحويل بنكي' if kind=='bank' else 'محفظة');u.g.wait_for_timeout(400)
  u.pick('البنك وطريقة التحويل' if kind=='bank' else 'المحفظة وطريقة التحويل',label+' معزول معدّل R18')
  text=u.snap(kind+'-checkout-live')
  assert 'ISOLATED-'+kind.upper()+'-ACCOUNT-01' in text and label+' معزول معدّل R18' in text and 'مرجع '+label+' المعزول' in text
  result[kind+'_admin_saved_to_checkout']=True
 result['delivery_admin_saved_to_cart']=True;result['ui_errors']=u.errors
 (O/'configuration-full-app-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2));print(json.dumps(result,ensure_ascii=False,indent=2))
