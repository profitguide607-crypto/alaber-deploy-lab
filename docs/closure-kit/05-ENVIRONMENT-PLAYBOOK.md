# 05 — دليل البيئة والمحاكاة
## «البيئة ليست عذراً» — سبعة مسارات بديلة إلزامية

---

## 1. المشكلة الفعلية (من المشروع نفسه)

README يذكر صراحةً: بيئة Sandbox الحالية `aarch64`، بينما أرشيف Flutter الرسمي المحدد يضم Dart host `x64`، وNDK/CMake المجلوبان `x86_64`؛ لذلك تعذّر تشغيل Flutter محلياً بـ`Exec format error`. Android SDK نُزّل، لكن emulator غير مثبّت و`/dev/kvm` غير موجود.

**هذا قيد حقيقي — وليس سبباً لترك بوابة بلا تشغيل.** الملف هذا يحوّله إلى مسار عمل.

---

## 2. المسارات السبعة (رتّبها من الأرخص إلى الأغلى)

| # | المسار | متى تختاره | كيف | ما يُثبت |
|---|---|---|---|---|
| **E1** | GitHub Actions `ubuntu-latest` | **الافتراضي دائماً** | workflow_dispatch يدوي، `subosito/flutter-action@v2` بإصدار مثبّت | `flutter analyze/test/build` + تقرير كامل |
| **E2** | GitHub Codespaces / Dev Container | تحتاج حلقة تطوير تفاعلية | `.devcontainer/devcontainer.json` بـimage Flutter x64 | تشغيل محلي موثّق داخل البيئة |
| **E3** | حاوية `--platform linux/amd64` | تحتاج JDK/Android SDK | `docker run --platform linux/amd64` على مضيف ARM | `flutter build apk` داخل الحاوية |
| **E4** | QEMU binfmt emulation | لا مضيف x64 متاح | `docker run --privileged tonistiigi/binfmt --install amd64` ثم E3 | نفس E3 ببطء أكبر (مقبول للتشغيل لا للأداء) |
| **E5** | جهاز/سيرفر x64 بعيد (SSH) | مشروع طويل | تشغيل بوابات على جهاز واحد مُخصص + تسجيل `uname -a` | كل البوابات + نتائج أداء حقيقية |
| **E6** | أجهزة حقيقية سحابية | اختبار جهاز/ANR/تثبيت | Firebase Test Lab أو BrowserStack | تثبيت/تحديث/ANR/RTL على جهاز فعلي |
| **E7** | إثبات اصطناعي موجّه | لا شيء متاح الآن | اختبارات وحدة/عقود تُشغَّل بلا SDK (Dart VM عبر `dart test`، Node عبر `node --test`) | منطق الأعمال فقط — **ليس** بديلاً عن البناء |

**قاعدة الاختيار:** E1 أولاً. إن لم يمكن، E2/E3. لا تُقبل E7 إلا لمنطق خالص، وتُسجَّل صراحةً أن البناء لم يُثبت.

---

## 3. ملف Dev Container جاهز (انسخه إلى `.devcontainer/devcontainer.json`)

```json
{
  "name": "alaber-x64",
  "image": "mcr.microsoft.com/devcontainers/base:ubuntu-24.04",
  "features": {
    "ghcr.io/devcontainers/features/java:1": { "version": "21" },
    "ghcr.io/devcontainers/features/node:1": { "version": "22.13.0" }
  },
  "postCreateCommand": "sudo apt-get update && sudo apt-get install -y curl git unzip xz-utils zip libglu1-mesa clang cmake ninja-build pkg-config libgtk-3-dev && git clone --depth 1 -b stable https://github.com/flutter/flutter.git /opt/flutter",
  "remoteEnv": { "PATH": "/opt/flutter/bin:${containerEnv:PATH}" },
  "customizations": { "vscode": { "extensions": ["Dart-Code.flutter", "Dart-Code.dart-code"] } }
}
```

---

## 4. Workflow يدوي لبوابات Flutter (انسخه إلى `.github/workflows/phase-gates.yml`)

```yaml
name: Phase Gates
on:
  workflow_dispatch:
    inputs:
      phase: { description: 'PH-0..PH-7', required: true }
jobs:
  flutter-gates:
    runs-on: ubuntu-latest
    timeout-minutes: 40
    defaults: { run: { working-directory: app } }
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { flutter-version: '3.47.7', channel: stable, cache: true }
      - run: flutter --version
      - run: flutter pub get
      - run: flutter analyze --no-fatal-infos
      - run: flutter test --coverage
      - run: flutter build web --release
      - run: flutter build apk --release --split-per-abi
      - uses: actions/upload-artifact@v4
        with:
          name: gates-${{ inputs.phase }}-${{ github.sha }}
          path: |
            app/build/web/
            app/build/app/outputs/flutter-apk/
            app/coverage/
```

**إلزامي:** بعد التشغيل، انسخ `runner_name`، `steps`، وأعداد الاختبارات إلى `EV` الخاص بالبوابة. إن ظهر `steps: []` → **فشل بنيوي**، لا نجاح.

---

## 5. بروتوكول «لا عذر» (No-Excuse Protocol)

لكل بوابة حُجبت، املأ هذا البلوك في `EV`:

```text
GATE: G-1-B (flutter build apk)
EXPECTED: بناء APK موقّع preview
ENV-BLOCK: بيئة aarch64، لا NDK x64، لا kvm
ATTEMPTED: [E1 GitHub Actions run #123] → FAILED (سبب: ...)
           [E3 container --platform linux/amd64] → PASSED (build succeeded, 2 artifacts)
RESULT: PASSED via E3  → SHA: <sha>, artifact: <name>, size: <MB>
RESIDUAL: لم يُختبر التثبيت على جهاز حقيقي → NB-11 (مالك: Android, 2026-11-20)
```

**لا يُقبل:** `NOT RUN — لا يوجد SDK`. هذا ليس نتيجة، بل توقف.

---

## 6. جدول توزيع البوابات على المسارات

| البوابة | المسار المفضّل | بديل | لا يُقبل |
|---|---|---|---|
| `npm ci && npm test` | أي مضيف (Node x64) | E1/E2/E3 | — |
| `flutter analyze/test` | E1 | E2/E3 | E7 وحده |
| `flutter build web` | E1 | E2/E3 | — |
| `flutter build apk` | E1 / E3 | E4 | E7 |
| تثبيت على جهاز | E6 | جهاز يدوي موثّق | محاكي بلا kvm فقط |
| DAST | E1 (خدمة) | E5 | — |
| restore drill | E1 + SQLite | E5 | — |
| iOS build | macOS runner | E6 | غير قابل للاستبدال بـLinux |

---

## 7. تحذيرات تشغيلية (من تجربة المشروع)

1. **لا تعتمد على `flutter` من أرشيف ARM على مضيف aarch64** — سيعطي `Exec format error`.
2. **NDK/CMake x86_64 فقط** — بناء Android على ARM ينتج أخطاء غامضة؛ استخدم E3.
3. **`/dev/kvm` غائب** → emulator غير عملي؛ استخدم E6 أو جهازاً فعلياً.
4. **Android SDK نُزّل مسبقاً** — لا تُعِد تنزيله في كل مرة؛ خزّنه في cache الـworkflow.
5. **كل تشغيل بوابة يجب أن يُسجَّل**، ولو فشل. الفشل المسجّل أصل؛ الفشل المخفي دين.
