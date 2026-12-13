# PH-7 — Storefront & Catalog Excellence (Amazon-style)

Status: **PARTIAL — code + tests green, device build pending toolchain**
Date: 2026-10-27

## Delivered in code
| # | Capability | File | Test |
|---|---|---|---|
| 7.1 | Product types (tree, search, required/filterable attrs) | `app/lib/features/catalog/amazon/catalog_models.dart` | `test/features/amazon_catalog_test.dart` |
| 7.2 | Multi-image album, 10-image cap, single cover, reorder | same + `product_album_gallery.dart` | same |
| 7.3 | Standalone 3-step catalog editor (identity → album → price/attrs) | `catalog_editor_screen.dart` | rule tests |
| 7.4 | Browse-by-type screen | `product_type_browser.dart` | type tests |
| 7.5 | Offers math (percentage/fixed/bundle/free-shipping, min qty) | `catalog_models.dart` | offer tests |
| 7.6 | Album tables + types + attributes + offers (server) | `server/src/migrations/059_*`, `server/src/catalog/product-album.ts` | `server/test/phase-ext.test.mjs` |
| 7.7 | WhatsApp OTP registration (cash → ledger, credit → CR doc + trade name) | `customers/customer_registration.dart`, `customer_registration_screen.dart` | `test/features/customer_registration_test.dart` |
| 7.8 | Delivery zones/methods/quote + shipment state machine + timeline | `shipping/shipping.dart`, `shipment_tracking_screen.dart` | `test/features/shipping_workflow_test.dart` |
| 7.9 | WhatsApp auto-reply + Arabic normalisation + owner handoff + FAQ | `connect/whatsapp_autoreply.dart` | `test/features/whatsapp_autoreply_test.dart` |

## Routes added
`/product-types`, `/catalog-editor`, `/register`, `/shipments`

## Guest login
Unchanged. Registration is a storefront route, not a login-policy change; the
guest cart and guest session tables (`guest_sessions`, `guest_cart_items`) are
untouched.

## Migration collision (root cause, fixed)
Migrations 001–058 already own `product_types`, `product_type_attributes`,
`product_album_images`, `product_attribute_values`, `product_offers`,
`shipments`, `shipment_events`. `CREATE TABLE IF NOT EXISTS` silently kept the
legacy shape and every new index failed with `no such column`. All new tables
are namespaced `x7_*`, so legacy schema is preserved byte-for-byte.

## Known non-blockers
- Live WhatsApp OTP needs Meta credentials (`WHATSAPP_PHONE_NUMBER_ID`,
  `WHATSAPP_ACCESS_TOKEN`, approved template `alaber_otp_ar`). Without them the
  screen shows the code locally and says so.
- Owner-number routing works with a phone number only (`ownerPhone`).
