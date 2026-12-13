# BLOCKERS — ROUND 40
1. **PCM-BUILD-01 / BLOCKED_BY_RAM** — `swapon: /swapfile2: swapon failed: Operation not permitted` (exit 255). الحاوية تمنع swap؛ dart2js يُقتل بمُشير 9 عند ~2GB. الحل: `ubuntu-latest` (7GB) أو مضيف ≥8GB.
2. **الأرشيف / BLOCKED_BY_OWNER_AUTH** — `git ls-remote https://github.com/yemenfasterb/Yemenfast-closure-archive.git` → `remote: Repository not found.` لم يُنقل ولم يُحذف أي round أو نسخة بيانات (§9).
3. **PCM-AST-02a** — لم يُنتَج اختبار فاشل يُثبت الصف المزدوج؛ يحتاج حاوية Riverpod كاملة. أُبقي مفتوحاً.
4. **PCM-QA-01** — 26 صف نقر تحتاج مرشح ويب يعمل (يعتمد على BLOCK-01).
5. **مصفوفة النقر/الجهاز** — `/dev/kvm` غير موجود؛ لا محاكي؛ لا مضيف ثانٍ.
