# R87 — الدفع المعلّق ثم إغلاق ديون التغطية

- الفرع: `fix/production-closure-round-074`
- خط الأساس: `c6331f460d4c14921b3d2d7147a6fcfd6389c1ab` (رأس R86 المحلي)
- البند: `LEGACY-R23-03` — `software_complete=true` معلّق · `production_accepted=false`
- التاريخ: 2026-11-25
- HALT: **لم يُطلق** — الخطوة 0 نجحت، والاختباران الجديدان نجحا من التشغيل الأول بعد إصلاح التهيئة.

## 1. الخطوة 0 — دفع المعلّق (أولًا، وقبل أي عمل برمجي)

| البند | القيمة |
|---|---|
| الحالة قبل | شجرة نظيفة · HEAD = `c6331f46` · متقدّم 4 على `origin` |
| `git ls-remote` قبل الدفع | **exit 0** · `d25ce6679b207b7f8b632161e1df34a8b459bbe6  refs/heads/fix/production-closure-round-074` · `8e13e801f115c9f50a5693224000b30d6408c6a9  refs/heads/main` |
| `git push` | **exit 0** · `d25ce66..5346b78  fix/production-closure-round-074` |
| `ls-remote` بعد الدفع | **exit 0** · `5346b783b60a36308aee3f0930d5b4b0ec559845` = HEAD المحلي |
| `main` | `8e13e801f115c9f50a5693224000b30d6408c6a9` — **لم يُمسّ** |

**الحادث السابق وحلّه:** فشل R86 كان `could not read Username` أي **لا اعتماد مُقدَّم أصلًا**، لا توكن مرفوض. بعد توفير اعتماد صالح، صار `ls-remote` ناجحًا فورًا — فالخلل كان في القناة لا في الشبكة ولا في الفرع.

**سياسة الاعتماد المتبعة:** التوكن محفوظ **خارج المستودع** في `$HOME/.git-credentials` بصلاحية `600`، عبر `credential.helper store`؛ لم يُكتب في `url` البعيد، ولا في `.git/config`، ولا في أي ملف تحت `docs/`، ولا في أي التزام أو سجل.
`git grep 'ghp_<REDACTED>' HEAD` = **0 نتيجة**. `credential.helper=store` يبقى مضبوطًا في إعداد المستودع المحلي (خارج التتبّع) لاستخدامه حتى انتهاء الصلاحية، ولا يُدفع مع أي التزام.

## 2. الخطوة 1 — `refunds.event`: من دَين إلى تغطية مباشرة

`server/test/refund-event-service.test.mjs` — 3 حالات على حاوية Nest حقيقية + SQLite مُهاجَرة + JWT + `role-admin`، بلا كعب خدمة. المستدعي الوحيد في المنتج: `aftercare.controller.ts:29`.

| # | الحالة | النتيجة |
|---|---|---|
| 1 | `posted` على استرداد `reserved` (مراجع مستقل + مرجع تحويل + تأكيد تنفيذ) | `status='posted'` · صف حدث واحد · `evidence_reference=R87EV-PAYOUT-P-0001` · `journal_entry_id` منشور بـ`source_type='customer_refund'` و`source_id` = الاسترداد · تدقيق `['refund.reserved','refund.posted']` |
| 2 | `not_sent` | `status='not_sent'` · `journal_id=null` · صف حدث واحد · تدقيق `['refund.reserved','refund.not_sent']` |
| 3 | موظف شركة أخرى (admin على `company-2` فقط) يضع حدثًا على استرداد `company-1` | **404** · **صفر صف حدث** · **صفر صف تدقيق** |

حاجزان مثبتان عمليًا: `refund_event_validate` (مراجع مستقل + قيد يومية مطابق) و`:95` (منع المراجع نفسه) — الحالة 1 تمرّ بمراجع مختلف عن مُنشئ الاسترداد، والحالة 3 تُرفض قبل أي كتابة.

## 3. الخطوة 2 — `submitGuest` / `listGuest`: من صفر تغطية إلى 4 حالات

`server/test/guest-return-request.test.mjs` — جلسات ضيف حقيقية (`guest_sessions.token_hash = sha256(token)`)، مسار HTTP حقيقي `/v1/guest/orders/:orderId/return-requests`.

| # | الحالة | النتيجة |
|---|---|---|
| 1 | جلسة ضيف حيّة تُنشئ طلبًا | **201** · `guest_session_id` = جلسة الطلب · `company_id=company-1` · `user_id=null` · `principal_key='guest:<id>'` · `state='pending_review'` · تدقيق `customer.return.requested` |
| 2 | جلسة منتهية (`expires_at` في الماضي) + جلسة حيّة بلا توكن معروف | **404 · 404** · صفر طلب مكتوب في الحالتين |
| 3 | `listGuest` بجلسة حيّة | **200** · عنصر واحد فقط (طلب الجلسة) · لا تسريب للتوكن في الاستجابة |
| 4 | جلسة شركة B تحاول قراءة/كتابة طلب شركة A | **404 قراءة · 404 كتابة** · صفر كتابة · لا يظهر معرّف جلسة A · وتاريخ جلستها هي نفسها فارغ |

عزل الشركات مُثبت على مسار الضيف: `activeUnlinkedGuest` يطابق `token_hash` + الصلاحية + غياب الربط، و`guest()` يطابق `company_id` و`warehouse_id` و`guest_session_id` (`customer-return.service.ts:23`).

## 4. معايير القبول — الأرقام الفعلية

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| الخطوة 0: الدفع | نجاح · الرأس = `c6331f46`+ | **نجح** · `5346b78` ثم رأس الجولة |
| `main` لم يُمسّ | `8e13e801…` | **`8e13e801f115c9f50a5693224000b30d6408c6a9`** |
| `refund-event-service.test.mjs` | 3/3 | **3/3** |
| `guest-return-request.test.mjs` | 4/4 | **4/4** |
| `return-refund-link.test.mjs` منفردًا | 12/12 | **12/12** |
| `return-refund-isolation-http.test.mjs` | 1/1 | **1/1** |
| `refund-request-service.test.mjs` | 4/4 | **4/4** |
| `refund-summary.test.mjs` | 2/2 | **2/2** |
| `npm run build` / `lint` | 0 / 0 | **0 / 0** |
| `npm test` | ≥1023 · fail 0 | **1023 / 1023 · fail 0 · skipped 0** |
| بوابة `--mode audit` | 0 أخطاء | **exit 0 · errors 0 · software_open 39** |
| بوابة `--mode preview` | 39 لا تزيد | **39** (exit 1) |
| بوابة `--mode production` | 89 لا تزيد | **89** (exit 1) |
| `TASKS.json` | لم يُمسّ | **0 سطر فرق** · blob `b8b515aa…` |
| الدمج | لا | **لا** |

## 5. الانحرافات

1. **`refunds.request` لا يُقبل بلا رصيد دائن:** التشغيل الأول لاختبار `refunds.event` فشل بـ`Refund exceeds unreserved credit`، لأن الاسترداد يُحجز على رصيد عميل حقيقي. أُضيف في التهيئة مرتجع مبيعات واحد لكل طلب عبر المسار HTTP الحقيقي (`POST /companies/:companyId/invoices/:invoiceId/returns`) قبل الاسترداد — لم يُخفَّف أي تأكيد.
2. **تهيئة undefined في اختبار الضيف (3 تكرارات إصلاح، كلها في التهيئة):** (أ) `UNIQUE(customers.company_id)` للعميل الضيف ⇒ إعادة استخدام صف الضيف لكل شركة؛ (ب) `orders.user_id NOT NULL` ⇒ صف مالك بذري حقيقي من `/auth/register` والربط عبر `guest_session_id`؛ (ج) `FOREIGN KEY` عند إشارة الطلب لجلسة غير موجودة ⇒ جلسة حقيقية بتوكن غير مُسلَّم. **لا تغيير في أي تأكيد، ولا كعب خدمة.**
3. **`credential.helper=store` باقٍ في إعداد المستودع المحلي** (خارج التتبّع) لاستخدام الاعتماد حتى انتهاء صلاحيته؛ لا أثر له في أي التزام أو ملف مُتتبَّع.
4. عدد الاختبارات **1023** (كان 1016): +3 (event) +4 (guest) = +7.

## 6. الديون المتبقية بعد R87 (انخفضت من 6 إلى 4)

| # | الدَّين | الحالة بعد R87 |
|---|---|---|
| 1 | `refunds.event` بلا اختبار مباشر | **مُغلق** (3/3) |
| 2 | `submitGuest`/`listGuest` بلا أي تغطية | **مُغلق** (4/4 مع عزل شركتين) |
| 3 | `customer-return-projection.ts:4-7,10-12` عزل بالوكالة | يبقى — مُثبت بمستدعيَين موثوقين (R86 §6) |
| 4 | الطبقة الخدمية لدورة الحياة الكاملة | يبقى — مؤجَّل بقرار موقَّع (R85) |
| 5 | `production_accepted` لـR23-03 | يبقى — جهاز المالك، غير برمجي |
| 6 | `LEGACY-R23-02` | يبقى — محجوب بسلسلة الاعتماد + جهاز المالك |

## 7. صفر إغلاق كامل

`software_complete=true` · `production_accepted=false` · `publication_authorized=false` · `final_builds_authorized=false` · `production_ready=false` · `full_closure=false`.
البوابات: preview **39** · production **89**. `items_closed_this_round = 0`. لا دمج. `main` = `8e13e801…`.

## 8. نقطة الاستئناف (الجولة 88)

- الديون البرمجية المتبقية اثنان فقط: عزل projection بالوكالة (بند تقوية) والطبقة الخدمية للدورة الكاملة (مؤجَّلة بقرار موقَّع).
- الجولة 88 = قرار المالك: **جلسة قبول على جهازه** لـ`production_accepted` (R23-03 + R23-02 معًا)، أو بدء بند جديد من الـ39 المفتوحة.
- لا جلسة قبول برمجيًا، ولا إغلاق كامل بلا جهاز المالك. لا دمج.
