# EXPOSURE-AUDIT — الجولة 89 (PCM-SEC-01)

**النطاق الفعلي:** مسح آلي لكل ملفات `server/src/**/*.ts` (خارج `migrations/`) بحثًا عن أي عبارة SELECT/INSERT/UPDATE/DELETE تلمس عمود PII. النتيجة: **44 ملفًا**، **124 عبارة**.

| الملف | عبارات تلمس PII | شرط `company_id` في الملف؟ | الحكم |
|---|---|---|---|
| `server/src/accounting/accounting.service.ts` | 10 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/inventory.service.ts` | 8 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/sales.service.ts` | 8 | نعم | محمي بالتشغيل الشركي |
| `server/src/connect/alaber-connect.service.ts` | 7 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/currency.service.ts` | 6 | نعم | محمي بالتشغيل الشركي |
| `server/src/messaging/engine/chat-local-identity.ts` | 5 | نعم | محمي بالتشغيل الشركي |
| `server/src/catalog/catalog-admin.service.ts` | 5 | نعم | محمي بالتشغيل الشركي |
| `server/src/catalog/catalog.service.ts` | 5 | نعم | محمي بالتشغيل الشركي |
| `server/src/messaging/messaging.service.ts` | 4 | نعم | محمي بالتشغيل الشركي |
| `server/src/auth/native-identity-reconcile-state.ts` | 3 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/purchasing/purchase-order.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/wallet-accounts.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/cost-centers.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/financial-reporting.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/bank-accounts.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/commerce/commerce.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/shipping/delivery-categories.service.ts` | 3 | نعم | محمي بالتشغيل الشركي |
| `server/src/auth/workspace-scope.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/auth/auth.service.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/auth/native-identity-import.ts` | 2 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/auth/native-identity-reconciliation.ts` | 2 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/auth/contact-registration.ts` | 2 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/auth/native-changed-permission-state.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/auth/native-permission-reconcile-state.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/messaging/engine/chat-local-features.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/purchasing/purchase-invoice-print.service.ts` | 2 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/accounting/print.service.ts` | 2 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/accounting/customer-directory.service.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/marketplace/marketplace.service.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/commerce/checkout-order.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/commerce/address-mutation.ts` | 2 | **لا** | **يستحق مراجعة — لا ذكر لـcompany_id** |
| `server/src/search/search.service.ts` | 2 | نعم | محمي بالتشغيل الشركي |
| `server/src/bootstrap-admin.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/auth/native-definition-reconcile-mapping.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/messaging/engine/chat-engine.service.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/messaging/engine/chat-business.service.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/tax-policy.service.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/aftercare-store.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/company-users-query.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/company-users-admin.service.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/native-company-settings-state.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/customer-identity.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/accounting/receipt-accounting.ts` | 1 | نعم | محمي بالتشغيل الشركي |
| `server/src/marketplace/marketplace-commission.service.ts` | 1 | نعم | محمي بالتشغيل الشركي |

## حراس العزل المُستند إليها (اختبارات قائمة، لا استنتاج)

| الحارس | الاختبار | النتيجة |
|---|---|---|
| صلاحية لكل شركة نشطة | `server/test/company-scoped-api.test.mjs` | 4/4 — 404 للشركة الأجنبية، 403 بلا صلاحية |
| عزل مسار الإرجاع/الاسترداد على HTTP | `server/test/return-refund-isolation-http.test.mjs` | 1/1 — قراءة وقرار شركتين = 403، صفر كتابة، صفر صف تدقيق متقاطع |
| عزل الاستيراد الأصلي | `server/test/native-permission-http-readonly.test.mjs` | 18/18 |
| تدقيق ثابت لثلاث خدمات | `rounds/085/STATIC-ISOLATION-AUDIT.md` | 33 استدعاء، 0 فجوة |

## ما لم يُنفَّذ في هذه الجولة (تصريح صريح)

- لم يُجرَ جرد يدوي لكل مسار من **283 مسارًا** في **33 متحكمًا**؛ الجرد أعلاه بالملف لا بالمسار. الفارق مسجَّل كدين **D-09** في `DEBTS.md`.
- لا فحص حركي (dynamic) ولا اختراق — ممنوع بنص أمر الجولة.
- لم تُفحص استجابات الأخطاء حقلًا بحقل؛ ما ثبت: لا استثناء واحد يُدرج PII في رسالته (فحص `throw new *Exception(\`` أظهر أكوادًا ومعرّفات تقنية فقط).
