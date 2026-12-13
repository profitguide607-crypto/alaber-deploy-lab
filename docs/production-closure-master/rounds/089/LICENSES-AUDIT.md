# LICENSES-AUDIT — الجولة 89 (PCM-SEC-01)

**لا تعديل على أي اعتمادية.**

## الملفات القانونية في الجذر

| الملف | موجود؟ | ملاحظة |
|---|---|---|
| `LICENSE` | **نعم** | «AlABER — Proprietary Software License v1.0 — Effective 2026-10-27» |
| `THIRD-PARTY-NOTICES.md` | **نعم** | 39,391 سطرًا / 1.7MB، يُعيد نصوص التراخيص حرفيًا |
| `NOTICE` مستقل | لا | غير مطلوب: الإشعارات مدمجة في `THIRD-PARTY-NOTICES.md` |

## Node (18 حزمة — 13 تشغيل + 5 تطوير)

| الحزمة | الإصدار | الترخيص | متوافق تجاريًا؟ |
|---|---|---|---|
| `@nestjs/common` | ^11.0.0 | MIT | نعم |
| `@nestjs/core` | ^11.0.0 | MIT | نعم |
| `@nestjs/platform-fastify` | ^11.0.0 | MIT | نعم |
| `@noble/hashes` | 2.4.0 | MIT | نعم |
| `bidi-js` | 1.1.0 | MIT | نعم |
| `class-transformer` | ^0.5.1 | MIT | نعم |
| `class-validator` | ^0.14.1 | MIT | نعم |
| `fontkit` | ^2.0.4 | MIT | نعم |
| `pdfkit` | ^0.20.2 | MIT | نعم |
| `reflect-metadata` | ^0.2.2 | Apache-2.0 | نعم |
| `rxjs` | ^7.8.2 | Apache-2.0 | نعم |
| `tar` | 7.5.22 | BlueOak-1.0.0 | نعم |
| `ws` | 8.22.2 | MIT | نعم |
| `@types/node` | ^22.0.0 | MIT | نعم |
| `@types/pdfkit` | ^0.17.6 | MIT | نعم |
| `@types/ws` | 8.18.2 | MIT | نعم |
| `tsx` | ^4.19.0 | MIT | نعم |
| `typescript` | ^5.7.0 | Apache-2.0 | نعم |

## Flutter/Dart (163 حزمة مستضافة)

| الترخيص | العدد |
|---|---|
| BSD | 116 |
| MIT | 34 |
| Apache-2.0 | 10 |
| MPL-2.0 | 3 |

### ما يحتاج انتباهًا

| الحزمة | الإصدار | الترخيص | الأثر |
|---|---|---|---|
| `dbus` | 0.7.15 | MPL-2.0 | سطح مكتب Linux فقط — لا يدخل APK/iOS/Web |
| `geoclue` | 0.1.1 | MPL-2.0 | سطح مكتب Linux فقط — لا يدخل APK/iOS/Web |
| `gsettings` | 0.2.8 | MPL-2.0 | سطح مكتب Linux فقط — لا يدخل APK/iOS/Web |

**MPL-2.0** ترخيص ملفّي (file-level copyleft): يفرض نشر التعديلات على ملفات الحزمة نفسها فقط، لا على منتج مغلق يستدعيها. الحزم الثلاث (`dbus`, `geoclue`, `gsettings`) تمر عبر `geolocator_linux`/`flutter_local_notifications_linux` — سطح مكتب فقط، ولا تُشحن في Android/iOS/Web. النتيجة: **لا مانع في المسار المُشحَن**، وتبقى مراجعة قانونية إن نُشر سطح مكتب → D-05.

## ملفات ترخيص محلية غائبة (من `THIRD-PARTY-NOTICES.md` نفسه)

`fontkit 2.0.4` · `brotli 1.3.3` · `dfa 1.2.0` · `abstract-logging 2.0.1` · `@tokenizer/token 0.3.0` · `flutter_localizations` · `flutter_test` · `flutter_web_plugins` (الأخيرة من SDK فلا ترخيص منفصل) → **D-06**.

## الحكم

**0 حزمة غير متوافقة في المسار المُشحَن.** لا GPL/AGPL في أي اعتمادية مباشرة أو غير مباشرة.宗的 MPL الثلاث خارج حزمة الإصدار.
