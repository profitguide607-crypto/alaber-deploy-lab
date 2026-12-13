from ui_common import UI,O
import re,json
with UI() as u:
 u.open('/admin/delivery-categories');u.snap('shipping-archived-admin-state')
 b=u.g.get_by_role('button',name=re.compile('^تفعيل'));assert b.count()==1,u.g.locator('body').aria_snapshot();b.click();u.g.wait_for_timeout(300)
 u.click('تعديل الاسم والمبلغ',True);u.pick('العملة','USD');fee=u.g.get_by_role('textbox',name='مبلغ التوصيل (USD)',exact=True);fee.click();u.g.keyboard.type('2',delay=100);u.click('حفظ');u.g.wait_for_timeout(600)
 u.open('/cart');text=u.snap('shipping-usd-hidden-for-yer-order');assert 'لا فئات توصيل معتمدة بعملة الطلب' in text
 u.open('/admin/delivery-categories');u.click('تعديل الاسم والمبلغ',True);u.fill('اسم الفئة','توصيل معزول معدّل R18');u.pick('العملة','YER');fee=u.g.get_by_role('textbox',name='مبلغ التوصيل (YER)',exact=True);fee.click();u.g.keyboard.type('25',delay=100);u.click('حفظ');u.g.wait_for_timeout(700)
 u.open('/cart');u.pick('فئة التوصيل المعتمدة','توصيل معزول معدّل R18');text=u.snap('shipping-final-total-125');assert 'الإجمالي 125' in text,text
 u.open('/admin/customers');text=u.snap('customer-search-final');assert 'بحث العملاء' in text and 'إعادة المحاولة' not in text
 assert not u.errors,u.errors
 result={'source_commit':'e50757bde8f578ce90a4bcbc0773cd94ae66faa9','actual_full_application':True,'scope':'isolated cloned browser profile, all configuration writes through UI, original profile checksummed unchanged','bank_profile_persisted_and_public_account_visible':True,'wallet_profile_persisted_and_public_account_visible':True,'linked_ledgers_shown':['1110','1130'],'bank_activation_hides_unpublished_method':True,'shipping_archive_hides_category':True,'shipping_reactivation_visible':True,'shipping_currency_usd_filtered_for_yer_order':True,'shipping_name_fee_edit_total125_once':True,'customer_search_label_correct':True,'customer_empty_state_not_network_error':True,'new_orders':0,'new_receipts':0,'new_journals':0,'financial_collection_verified':False,'full_sales_cycle_accepted':False,'production_build_accepted':False,'new_gate_acceptance':0,'evidence':['full-app-final.txt','shipping-finish.txt','ui/bank-final-checkout.png','ui/wallet-final-checkout.png','ui/shipping-final-total-125.png'],'ui_errors_final_session':u.errors}
 (O/'full-app-settings-acceptance.json').write_text(json.dumps(result,ensure_ascii=False,indent=2));print(json.dumps(result,ensure_ascii=False,indent=2))
