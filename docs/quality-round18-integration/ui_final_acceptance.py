from ui_common import UI,O
import struct,zlib,json
# Valid RGB test pixels; no product/demo asset is placed in runtime source.
def chunk(tag,data):return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
icon=O/'verified-isolated-icon.png';icon.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',64,64,8,2,0,0,0))+chunk(b'IDAT',zlib.compress((b'\x00'+bytes([22,70,107])*64)*64))+chunk(b'IEND',b''))
result={'source_commit':'e50757bde8f578ce90a4bcbc0773cd94ae66faa9','actual_full_application':True,'isolated_clone':True,'production_build_acceptance':False,'collection_verified':False,'new_orders':0,'new_receipts':0,'new_journals':0}
with UI() as u:
 u.open('/admin/banks');admin=u.snap('final-linked-ledgers');assert 'حساب الأستاذ: 1110' in admin and 'حساب الأستاذ: 1130' in admin
 result['linked_ledger_codes_visible']=['1110','1130']
 for kind,label in [('bank','بنك'),('wallet','محفظة')]:
  u.click('^'+label+' معزول معدّل R18',True);u.g.wait_for_timeout(450)
  with u.g.expect_file_chooser() as chooser:u.click('اختيار الأيقونة')
  chooser.value.set_files(str(icon));u.g.wait_for_timeout(700);u.snap(kind+'-valid-icon-preview')
  marker=O/(kind+'-validated-icon-save');assert not marker.exists();marker.write_text('one icon-only profile update');u.click('حفظ');u.g.wait_for_timeout(1000)
  u.open('/cart');u.pick('فئة التوصيل المعتمدة','توصيل اختبار معزول R18');u.click('تحويل بنكي' if kind=='bank' else 'محفظة');u.pick('البنك وطريقة التحويل' if kind=='bank' else 'المحفظة وطريقة التحويل',label+' معزول معدّل R18')
  text=u.snap(kind+'-final-checkout');assert 'ISOLATED-'+kind.upper()+'-ACCOUNT-01' in text and 'مرجع '+label+' المعزول' in text
  result[kind+'_saved_profile_visible_in_checkout']=True
  u.open('/admin/banks')
 # Account activation is a publication rule, not evidence of collection.
 bank=u.g.get_by_role('button',name=__import__('re').compile('^بنك معزول معدّل R18'));bank.get_by_role('button',name='تعطيل الحساب',exact=True).click();u.g.wait_for_timeout(500)
 u.open('/cart');u.click('تحويل بنكي');text=u.snap('bank-disabled-hidden');assert 'لا توجد طريقة دفع منشورة' in text
 u.open('/admin/banks');bank=u.g.get_by_role('button',name=__import__('re').compile('^بنك معزول معدّل R18'));bank.get_by_role('button',name='تفعيل الحساب',exact=True).click();u.g.wait_for_timeout(500);result['bank_activation_controls_publication']=True
 # One category is edited/archived/reactivated rather than creating another.
 u.open('/admin/delivery-categories');u.click('أرشفة');u.open('/cart');text=u.snap('shipping-archived-hidden');assert 'لا فئات توصيل معتمدة' in text
 u.open('/admin/delivery-categories');u.click('تفعيل');u.click('تعديل الاسم والمبلغ');u.pick('العملة','USD')
 fee=u.g.get_by_role('textbox',name='مبلغ التوصيل (USD)',exact=True);fee.click();u.g.keyboard.type('2',delay=90);u.click('حفظ');u.g.wait_for_timeout(700);u.open('/cart');text=u.snap('shipping-foreign-currency-hidden');assert 'لا فئات توصيل معتمدة بعملة الطلب' in text
 u.open('/admin/delivery-categories');u.click('تعديل الاسم والمبلغ');u.fill('اسم الفئة','توصيل معزول معدّل R18');u.pick('العملة','YER');fee=u.g.get_by_role('textbox',name='مبلغ التوصيل (YER)',exact=True);fee.click();u.g.keyboard.type('25',delay=90);u.click('حفظ');u.g.wait_for_timeout(700)
 u.open('/cart');u.pick('فئة التوصيل المعتمدة','توصيل معزول معدّل R18');text=u.snap('shipping-updated-fee-once');assert '125' in text and '25' in text
 result.update(shipping_archive_reactivate=True,shipping_currency_filter=True,shipping_edited_name_fee_visible=True,shipping_fee_counted_once=True)
 u.open('/admin/customers');text=u.snap('customer-search-not-retry');assert 'بحث العملاء' in text and 'إعادة المحاولة' not in text
 result['customer_empty_state_not_network_error']=True;result['ui_errors']=u.errors;assert not u.errors
 (O/'full-app-settings-acceptance.json').write_text(json.dumps(result,ensure_ascii=False,indent=2));print(json.dumps(result,ensure_ascii=False,indent=2))
