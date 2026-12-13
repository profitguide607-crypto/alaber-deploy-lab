# AlABER Chat Engine — R34 source handoff

## Status / الحالة
This is an integrated, tested source increment, NOT a completed Production Ready certification of the full requested specification.
هذه جولة مصدرية فقط. لا يوجد بناء أو نشر جديد لهذه التغييرات. الموقع وAndroid b50 السابقان لا يحتويان تغييرات R34.
Do not replace a live workspace or clear restore_review_required. Use a separate authorized staging profile/database.

## Structure
- Flutter engine: app/lib/modules/assistant/chat_engine/{domain,application,infrastructure,presentation}/
- Existing inbox/routes retained: app/lib/modules/messaging/; ConversationView delegates to the new engine.
- API: server/src/messaging/engine/; existing NestJS module imports the services.
- Additive migration: server/src/migrations/071_chat_engine.ts. Migrations 001–070 are unchanged.
- .env.example: root of this source package; server-only secrets, never Flutter dart-defines.
- TLS/WSS reverse proxy template: deploy/chat-engine.nginx.conf.

## Implemented and tested scope
Registered authenticated users only; tenant and room membership on each operation.
Immutable canonical messages (SQLite UPDATE/DELETE triggers), archived=true and deleted=false, separate monotonic recipient receipts, keyed append-only audit.
✓ = server-stored; gray double-check = actual recipient acknowledgment; blue double-check = explicit read acknowledgment. Local UI does not pretend cross-device delivery.
Visible-message read acknowledgments are separate from delivery fetches. Background lifecycle disconnects the active chat socket.
Single-use 30-second WebSocket tickets minted by a Bearer-authenticated API; JWT session verification/revocation checked on events; origin allowlist, frame limits and reconnect/backoff.
Reply, controlled emoji reactions, plain-text forwarding preserving original content, explicit recipient selection; no automated financial actions.
Six themes, sound/mute preferences, pin/archive and merchant-only hide; labels remain a manual classification, NOT proof of payment.
Product detail share to a published support contact with confirmation, typed product reference and product-detail navigation.
Rules-based bounded summaries/reply drafts; draft insertion never sends automatically. This is not a generative model or a verified business outcome.
Private S3 presigned upload/commit/download service with limits, checksum, magic bytes, If-None-Match and short-lived access. Client image/PDF picker; images compressed before upload; no media blobs stored in SQLite. Temporary RAM/OS picker access is unavoidable during transfer; no permanent media cache is created by this module.
Optional daily encrypted whole-server SQLite snapshot to private S3, with SHA-256 manifest and AES-256-GCM. It is operator-level, not a per-merchant export API. Disabled until configured and externally accepted.

## Run safely — existing repository
Requirements: Node version supporting node:sqlite backup (the project Node runtime), npm, existing pinned Flutter SDK; Nginx for TLS/WSS staging. No SDKs or node_modules are bundled.
1. Make an operator backup first. Never run the commands against the user's trial database or an unreviewed restored profile.
2. Copy .env.example to .env in the repository root. Set a separate SQLITE_DATABASE_PATH and independent random AUTH_JWT_SECRET and CHAT_AUDIT_HMAC_KEY (at least 32 random bytes). Protect .env with file permissions; do not commit or expose it.
3. Set NATIVE_MESSAGING_ENABLED=true only in approved staging. Set CORS_ORIGINS and CHAT_ALLOWED_ORIGINS to the exact UI origin(s), no wildcard. Keep HOST=127.0.0.1 behind the proxy.
4. From server/: npm ci, then npm run build, then npm run start. The existing database service applies the additive migration. Do not hand-edit migration history/fingerprints.
5. From app/: flutter pub get. For a separate local-only development profile: flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://127.0.0.1:3000/v1 --dart-define=LOCAL_OFFLINE_REVIEW=false . Use http://localhost:8080 in the staging origin allowlists for that development case. The application network settings must explicitly allow that API. Never remove a restored profile's quarantine to make this work.
6. Production-like staging: configure deploy/chat-engine.nginx.conf for the actual host, certificate paths, web root, and API upstream. The older secure-edge.mjs is NOT a WebSocket proxy. Do not assume it forwards upgrades.
7. Use existing authorized company accounts. Merchant publishes service agents through the existing service directory. No trial accounts or contacts are seeded by the engine.
8. Open /#/messages. Test two separately authenticated clients before any production rollout; localhost transport tests do not replace a real TLS/device test.

## Storage
CHAT_MEDIA_ENABLED=false by default. For accepted staging, configure CHAT_S3_REGION, CHAT_S3_BUCKET, optional CHAT_S3_ENDPOINT, CHAT_S3_ACCESS_KEY/SECRET_KEY (or AWS workload credentials).
Use private bucket policy, TLS, encryption, versioning and a separately reviewed Object Lock/retention policy. The code does not confer legal WORM certification and cannot prevent an infrastructure administrator replacing a database.
S3 CORS: exact accepted UI origin; PUT/GET/HEAD; Content-Type, If-None-Match, x-amz-checksum-sha256, x-amz-server-side-encryption headers. No API Authorization/Cookie is sent to S3.
Images max4MiB before/after compression; PDF10MiB. Backend typed limits also exist for voice/video, but their end-user recording/transcoding/playback flow is NOT completed. Never label it as available merely because a MIME type is accepted server-side.
Short-lived signed links are authorized by current room membership and pre-join visibility. Store object pointers only; do not make a bucket public to fix previews.
Cloud checksums, CORS and conditional-write behavior still need actual-provider acceptance.

## Daily backup
Keep CHAT_DAILY_BACKUP_ENABLED=false until S3 and a separately escrowed CHAT_BACKUP_ENCRYPTION_KEY (64 hexadecimal characters) are accepted. When enabled, the process checks once per minute and snapshots if no successful backup exists in the past24h. It must remain running. It uploads .enc and .json manifest; no cloud delete path exists.
The manifest contains IV/tag and ciphertext SHA, not the encryption key. Backups include all server tenants and must never be exposed through merchant chat APIs. Use encrypted server/temp volumes and protected runtime identity.
Daily S3 upload and disaster recovery were NOT exercised here. A production restore drill and alerts are mandatory; the current scheduler logs a sanitized failure, not a complete monitoring service.

## Targeted tests only
server/: npm run build, then node --test test/chat-engine.test.mjs test/native-messaging.test.mjs test/security-headers.test.mjs test/http-security-config.test.mjs test/http-security-source-readonly.test.mjs
app/: flutter analyze --no-pub; flutter test --no-pub test/core/printing/r34_chat_engine_widget_test.dart test/core/printing/r33_native_messaging_test.dart
The full recorded selected Flutter regression set is listed in the evidence log (232 passes). Do not run all legacy sales/purchase test scripts against a business workspace.

## Explicit incomplete specification / mandatory next work
P0: verified guest name/phone onboarding + OTP provider + chat-only session, secure re-entry, and transactionally verified promotion/merge after a real successful purchase. Phone alone NEVER grants access; schema is present but no unsafe automatic merge is enabled.
P0: permanent legal archive for the assistant's own conversations, including legacy ephemeral floating chat; local reset/restore retention merge and archive durability beyond a device. Existing floating assistant memory deletion is not claimed to satisfy the new permanent-retention contract.
P0: real TLS/WSS two-device acceptance, S3 conditional uploads/downloads and backup/restore drill; exhaustive failure/revocation/maintenance tests. This source is not deployed.
P1: independent Android/iOS/Web push dispatch/registration, background delivery and badge over chat entry. ALABER_CHAT_CHANNEL constant/outbox are not a completed OS notification implementation.
P1: recording/drag-cancel voice, waveforms/playback speed, video compression, full emoji picker, GPS/contact pickers, and a Download-folder managed cache with safe cache-only purge. Browser/native download location is chosen by OS/user; not guaranteed by launchUrl.
P1: assistant/customer chat creation, customer-contact invitation UI, all-product-card sharing targets, product-card image/live price/cart action. Current product share is support-only and opens product detail for selection; it does not invent a price or auto-add an ambiguous variant.
P1: automatic welcome/away send, business quick-reply settings UI, group role/member management and staff transfer UI. Backend settings/contact/transfer APIs exist; these end-user workflows are not complete.
P1: inbox cursor pagination and loading older message windows in the UI, search across full archive/media, accurate availability/last-seen with consent, multi-instance ticket/event distribution, abuse reporting, legal retention/access policies, monitoring and load testing.
No E2EE claim. HMAC chain is not a qualified legal electronic signature. Labels/summaries are never evidence of paid status, resolved complaint or financial approval.

## Continuation
Read AGENTS.md, docs/quality-round21-production-closeout/chat-engine-r34/CONTINUITY.json and TASK-REGISTER.json. Keep b50 as the last built review candidate. Next review build should be b51 only after the remaining source scope and acceptance plan are completed, from one clean SHA for Web and Android.
