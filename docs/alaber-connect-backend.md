# AlABER Connect backend

## Database

Migration `031_alaber_connect` is immutable. Migration `032_alaber_connect_schema` is the compatibility/data-preserving conversion for databases where 031 already ran:

- `whatsapp_settings` → `merchants_connect_settings` (`company_id` → `merchant_id`)
- `merchant_knowledge` → `merchants_assistant_knowledge` (`company_id` → `merchant_id`), with `storefront_url`, `app_download_url`, and `custom_prompt`
- `whatsapp_conversations` → `assistant_conversations`, with `merchant_id`, nullable `customer_id`, `customer_phone`, `channel`, `screen_context`, `last_message`, and `bot_handling`/`human_needed`/`closed` status values
- `assistant_conversation_events` is a durable SQLite deduplication ledger for inbound webhook event IDs

Existing WhatsApp conversation rows are copied and status values are mapped; no `store_api_url` is used as a storefront/app URL.

## Authorization and conversations

- Merchant management endpoints still require `companies:manage` through the existing company access relation.
- `/assistant/chat` is app chat. A non-manager is accepted only when the access-token `sub` has an active `customers.user_id` row for the requested merchant. The body `customerId` is intentionally ignored.
- App-chat and WhatsApp messages are stored in `assistant_conversations`. Arabic and English handover keywords set `human_needed`; unsupported WhatsApp message types receive a text-only response.
- Product context is filtered through `company_product_prices`, so a product from another merchant is not exposed to the assistant.
- An empty WhatsApp access token during an update keeps the encrypted token already stored.
- Status responses retain the existing Flutter camelCase names and include `wabaId`; supported assistant locales are `ye`, `sa`, `eg`, and `en`.

## WhatsApp webhook

The handler verifies `X-Hub-Signature-256` before processing, resolves `metadata.phone_number_id` to an active merchant, atomically deduplicates event IDs, and then sends a text response through the Meta Cloud API. Registered numbers use the store assistant; unregistered numbers receive `nonRegisteredMessage` plus configured `storefront_url`/`app_download_url` links when present. The Graph version is configurable with `META_GRAPH_API_VERSION` and defaults to `v25.0`.

No undocumented external store API contract is assumed. Local `customers` lookup is the current registration path. `store_api_url` remains an optional backend connector URL only.

## Meta OAuth readiness

`oauthReady` is true only when all of the following are configured:

- `META_APP_ID`, `META_APP_SECRET`, `META_REDIRECT_URI`, and `META_ALLOWED_ORIGIN`
- `META_FACEBOOK_LOGIN_BUSINESS_CONFIGURED=true`
- `META_TECH_PROVIDER_APPROVED=true`
- a non-empty `META_BUSINESS_LOGIN_CONFIG_ID` (or `META_CONFIG_ID`)

The current Flutter screen supports the secured manual credential fallback and the test action subscribes the WABA to the configured webhook before sending a test message. It does not yet implement the Meta Embedded Signup v4 JS SDK callback or server-side code exchange; the OAuth button remains disabled rather than simulating authorization. Production automatic onboarding requires Tech Provider/Solution Partner approval, an HTTPS domain, Business Login Configuration, the v4 callback, and server-side code exchange after the v2/v3 sunset (2026-10-15).

## Deferred scope

WhatsApp durable queue/Redis delivery, abandoned-cart automation, and broadcast campaigns are **not implemented**. Current delivery is synchronous from webhook handling; Meta errors are not represented as a durable outbound queue. They require a separately designed worker/queue, retry policy, idempotency, rate limiting, and operational monitoring before being described as complete.
