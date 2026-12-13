# R93 — AUTHORITY AUDIT (كتابة البيانات على الجداول الحاكمة)
النطاق: `server/src/**` باستثناء `migrations/` (كتابة وقت الترحيل فقط). الجداول: users, user_company_access, user_company_roles, roles, permissions, companies, accounts, journal_entries, sales_invoices, sales_returns, customer_refund_requests.

## 1. نموذج التصريح في هذا المشروع (مُثبت بالقراءة)
لا يوجد `APP_GUARD` ولا `@Roles`/`@RequirePermission` — المسارات تستخدم `AccessTokenGuard` ثم **التحقق داخل الخدمة** عبر `AccountingService.assertCompanyPermission(userId, companyId, permission)` (`accounting.service.ts:61`)، خلال مساعدات محلية: `guard()` في `customer-refunds.service.ts:15-17`، `finance()` في `sales.service.ts:122-123`، و`assertCompanyWide` للتقارير. لذلك أي جرد يعتمد على decorators فقط يُنتج 100% «فجوات» زائفة — ولهذا استُخدم تحليل سلسلة الاستدعاء.

## 2. الحصيلة العددية
| التصنيف | العدد |
|---|---|
| مواضع كتابة (غير migrations) | **51** |
| تصريح صريح داخل نفس الدالة | 15 |
| يُصرَّح عبر مساعد/دالة عليا مُصرَّحة | 26 |
| سياق موقَّع (CLI بمفتاح مالك: `native-*`، `bootstrap-admin`) | 11 |
| تزويد تلقائي محصور بالشات (`chat-local-*`) | 6 |
| معاملة داخلية تُستدعى فقط من دالة عامة مُصرَّحة (`postEntryInTransaction`) | 2 |
| **غير مؤكَّد (يحتاج تتبّع استدعاء إضافي)** | **4** |
| كتابة داخل `migrations/` (وقت الترحيل) | 34 |

## 3. المسارات الحرجة — تفصيل
| الجدول | المسار | Guard/Role | company_id | سليم؟ |
|---|---|---|---|---|
| users | `auth.service.ts:277` register | مسار عام + حدّ محاولات (5/مصدر، 20/IP) | لا ينطبق | نعم (تصميم) |
| users | `auth.service.ts:185` changePassword | ملكية `userId` + إعادة تحقق كلمة المرور الحالية داخل المعاملة + جلسة نشطة | لا ينطبق | نعم |
| users | `native-identity-import.ts:37` / `-reconciliation.ts:47` | CLI موقّع HMAC (`native-*`) | لا ينطبق | نعم (أداة مالك) |
| user_company_access / roles | `company-users-admin.service.ts:74,75,94,114,139` | `companies:manage` + `users:manage` (:31-32) | `companyId` من المسار بعد التحقق | نعم |
| roles / permissions | `native-permission-import.ts:77,83,84`، `-reconciliation.ts:59-65` | CLI موقّع + hash مانيفست | لا ينطبق | نعم (أداة مالك) |
| accounts | `receipt-accounting.ts:23`, `customer-identity.ts:45`, `inventory.service.ts:173`, `wallet-accounts.service.ts:32`, `bank-accounts.service.ts:47`, `accounting.service.ts:99-131` | `accounting:write` / `companies:manage` | `company_id` في كل INSERT | نعم (عدا الأسطر الأربعة غير المؤكَّدة) |
| journal_entries | `accounting.service.ts:183,188` | داخل `postEntryInTransaction`، تُستدعى من `journal()`/`receipt()` بعد `accounting:write` | `company_id` في INSERT | نعم |
| sales_invoices | `sales.service.ts:58,110,115,175,202,241` | `accounting:write`/`payments:write` (:122-123, :220, :241) | `company_id` + قيود حالة | نعم |
| sales_returns | `sales.service.ts:367` | `accounting:write` | `company_id` | نعم |
| customer_refund_requests | `customer-refunds.service.ts:74` | `payments:write`+`orders:write`+`accounting:read` (:15-17) | `company_id` | نعم |
| companies | `accounting.service.ts:39,154` | `companies:manage` (:29,37,58) | `:companyId` بعد التحقق | نعم |

## 4. الفجوات غير المؤكَّدة (تُسجَّل، لا تُخفى)
| الملف:سطر | الدالة | السبب |
|---|---|---|
| `accounting/native-company-settings-state.ts:88` | `applyCompanySettings` | لم يُتبَّع مستدعيها في هذه الجولة |
| `accounting/customer-identity.ts:45` | `ensureCompanyCustomer` | نفس السبب |
| `accounting/native-account-keys.ts:52` | `bindNativeAccountKeys` | نفس السبب |
| `accounting/receipt-accounting.ts:23` | `receiptAccount` | نفس السبب |

هذه الأربعة ليست «فجوة مصادق عليها»، بل **حدّ تغطية الجرد**: أسماء الدوال المستخدمة في المسح الأولي لم تطابق التصدير الفعلي، فلم يُثبَت وجود مُصرِّح أعلى. تُغلق في جولة تالية بجرد أسماء تصدير ← مستدعين.

## 5. تخزين أسرار خام
| النتيجة | التفصيل |
|---|---|
| أعمدة `password`/`passwd`/`otp` خام | **صفر** |
| أعمدة أسرار في المخطط المُرحَّل (169 جدولًا) | 3 فقط: `merchants_connect_settings.encrypted_access_token`، `merchants_assistant_knowledge.encrypted_store_api_key` (كلاهما مشفّر بـ AES-GCM + nonce + tag)، `sync_entity_locks.owner_token` (رمز قفل جدولة، لا اعتماد مستخدم) |
| توكنات الجلسات | `refresh_sessions.token_hash` فقط (HMAC-SHA256) — لا توكن خام |
| `users.password_hash` | Argon2id/scrypt/حارسات `!…` غير قابلة للتحقق — **لا نص صريح** |

---

# R94 — إغلاق D-16: المواضع الأربعة غير المؤكَّدة

منهج: لكل موضع — قراءة الدالة + كل مستدعييها (`grep -rn`) + سلسلة الاستدعاء حتى
نقطة الدخول (HTTP/CLI) + وجود `company_id` في بيان الكتابة نفسه.

| الموضع | Guard/Role موجود؟ | company_id؟ | الحكم |
|---|---|---|---|
| `accounting/native-company-settings-state.ts:86-120` `applyCompanySettings` | نعم — مسار مُغلق: `http/native-identity-route.ts:22-30` يفرض loopback (`127.0.0.1`)، `x-alaber-private-import: sealed-v1`، secret/proof/workspaceId بست عشري 64؛ ثم `native-company-settings-reconcile.ts:14-41` يتحقق من توقيع HMAC على review1/review2/prepare، و`settingsOwner()` (:8-15) يثبت مالك الـworkspace + `is_active=1` + مطابقة code وfunctional_currency + توفيق الهوية | نعم — `c.companyId` في كل `UPDATE companies … WHERE id=?` و`INSERT … (company_id,…) `، و`ownerId` في `tax_settings_audit` | **محمي عبر سلسلة الاستدعاء** (مسار مالك مُغلق) — لا تغيير كود |
| `accounting/customer-identity.ts:4-70` `ensureCompanyCustomer` | نعم — مستدعيان فقط: `connect/alaber-connect.service.ts:32` داخل `chatIdentity` بعد محاولة `assertCompany(companies:manage)` (:21-27) وفيها `userId` هو الفاعل المصادَق؛ و`commerce/checkout-order.ts:124` بعد `canShopCompany(userId,companyId)` التي ترمي `ForbiddenException` (:112-113) | نعم — `companyId` معامَل مدقَّق: `SELECT … FROM companies WHERE id=? AND is_active=1` يرمي `NotFoundException` (:26-29)، وكل `INSERT` يحمل `company_id` | **محمي عبر سلسلة الاستدعاء** (صف عميل ذاتي لهوية مصادقة) — لا تغيير كود |
| `accounting/native-account-keys.ts:50-54` `bindNativeAccountKeys` | نعم — مسار مُغلق نفسه (`native-identity-route.ts:43`) بـloopback + sealed + HMAC على review1/review2/page/approval1، و`BEGIN IMMEDIATE` + `foreign_key_check` + idempotency | **نعم صريحًا في البيان:** `UPDATE accounts SET system_key=? WHERE id=? AND company_id=? AND system_key IS NULL` (:52) مع التحقق `changes!==1` | **محمي + company_id في البيان** — لا تغيير كود |
| `accounting/receipt-accounting.ts:11-28` `receiptAccount` | نعم — مستدعون: `accounting.service.ts:421` (مسار تحصيل بعد `assertCompanyPermission` + `assertWarehouseCostCenterAccess`)، `payments/payment-receipt.service.ts:53` (بعد `assertCompanyPermission(userId,companyId,'payments:write')` في :16)، وداخليًا من `deferInvoiceLines`/`recognizeReceipt` المستدعيين من المسارين نفسيهما | نعم — كل استعلام و`INSERT accounts(…)` يحمل `company_id` (:12، :19، :23-24) | **محمي عبر سلسلة الاستدعاء + company_id** — لا تغيير كود |

## الحصيلة النهائية للجرد
| القياس | R93 | R94 |
|---|---|---|
| مواضع كتابة على الجداول الحاكمة (خارج `migrations/`) | 51 | 51 |
| محمي داخل الدالة | 15 | 15 |
| محمي عبر سلسلة استدعاء موثّقة | 26 | 30 |
| **غير مؤكَّد** | **4** | **0** |
| أدوات CLI موقّعة / شات محصور / معاملة داخلية | 11 / 6 / 2 | 11 / 6 / 2 |

قاعدة: صفر إصلاح كود — كل المواضع الأربعة محمية بدليل مقروء؛ إضافة `assert` داخلها
كانت ستكون تكرارًا لتحقق قائم بلا مخالفة مثبتة.
