import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { canonicalApiBaseUrl, validateProductionReleaseConfig } from './validate-production-release.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));
const valid = {
  apiBaseUrl: 'https://api.alaber.example/v1/',
  approvedApiUrls: 'https://api.alaber.example/v1,https://backup.alaber.example/api/v1',
  releaseEnabled: 'true',
  signing: {
    keystoreBase64: Buffer.from('private test fixture').toString('base64'),
    storePassword: 'fixture-store-password', keyAlias: 'alaber', keyPassword: 'fixture-key-password',
  },
};

test('production URL validator accepts only canonical HTTPS API paths', () => {
  assert.equal(canonicalApiBaseUrl(valid.apiBaseUrl), 'https://api.alaber.example/v1');
  assert.throws(() => canonicalApiBaseUrl('http://api.alaber.example/v1'), /HTTPS/);
  assert.throws(() => canonicalApiBaseUrl('https://localhost/v1'), /public hostname/);
  assert.throws(() => canonicalApiBaseUrl('https://internal.local/v1'), /public hostname/);
  assert.throws(() => canonicalApiBaseUrl('https://127.0.0.1/v1'), /public hostname/);
  assert.throws(() => canonicalApiBaseUrl('https://user:secret@api.alaber.example/v1'), /credentials/);
  assert.throws(() => canonicalApiBaseUrl('https://api.alaber.example'), /API path/);
  assert.throws(() => canonicalApiBaseUrl('https://api.alaber.example/v1?token=x'), /query/);
});

test('production release requires explicit environment enablement, exact URL approval and signing inputs', () => {
  assert.deepEqual(validateProductionReleaseConfig(valid), {
    apiBaseUrl: 'https://api.alaber.example/v1', signingConfigured: true,
  });
  assert.throws(() => validateProductionReleaseConfig({ ...valid, releaseEnabled: 'false' }), /must be true/);
  assert.throws(() => validateProductionReleaseConfig({ ...valid, apiBaseUrl: 'https://evil.example/v1' }), /not an exact approved/);
  assert.throws(() => validateProductionReleaseConfig({ ...valid, approvedApiUrls: '' }), /must be configured/);
  assert.throws(() => validateProductionReleaseConfig({ ...valid, signing: {} }), /keystore and all signing values/);
  assert.throws(() => validateProductionReleaseConfig({ ...valid, signing: { ...valid.signing, keystoreBase64: 'AAAAA' } }), /keystore and all signing values/);
});

test('release validator exports the canonical approved URL for the subsequent build steps', () => {
  const directory = mkdtempSync(join(tmpdir(), 'alaber-release-test-'));
  try {
    const envFile = join(directory, 'github-env');
    execFileSync(process.execPath, [resolve(root, 'scripts/validate-production-release.mjs')], {
      env: {
        ...process.env,
        API_BASE_URL: valid.apiBaseUrl,
        ALABER_PRODUCTION_API_URLS: valid.approvedApiUrls,
        ALABER_PRODUCTION_RELEASE_ENABLED: valid.releaseEnabled,
        ALABER_ANDROID_KEYSTORE_BASE64: valid.signing.keystoreBase64,
        ALABER_ANDROID_KEYSTORE_PASSWORD: valid.signing.storePassword,
        ALABER_ANDROID_KEY_ALIAS: valid.signing.keyAlias,
        ALABER_ANDROID_KEY_PASSWORD: valid.signing.keyPassword,
        GITHUB_ENV: envFile,
      },
      stdio: 'pipe',
    });
    assert.equal(readFileSync(envFile, 'utf8'), 'ALABER_VALIDATED_API_BASE_URL=https://api.alaber.example/v1\n');
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

test('Android release manifest grants INTERNET in the main variant, not only debug', () => {
  const manifest = readFileSync(resolve(root, 'app/android/app/src/main/AndroidManifest.xml'), 'utf8');
  assert.match(manifest, /uses-permission\s+android:name="android\.permission\.INTERNET"/);
});

test('workflow builds one unified Web and Android app with protected production gates', () => {
  const workflow = readFileSync(resolve(root, '.github/workflows/flutter-build.yml'), 'utf8');
  assert.match(workflow, /environment:\s*production/);
  assert.match(workflow, /ALABER_PRODUCTION_RELEASE:\s*'true'/);
  assert.match(workflow, /vars\.ALABER_PRODUCTION_RELEASE_ENABLED/);
  assert.match(workflow, /vars\.ALABER_PRODUCTION_API_URLS/);
  assert.match(workflow, /secrets\.ALABER_ANDROID_KEYSTORE_BASE64/);
  assert.match(workflow, /--dart-define="API_BASE_URL=\$API_BASE_URL"/);
  assert.match(workflow, /--dart-define="API_BASE_URL=\$ALABER_VALIDATED_API_BASE_URL"/);
  assert.match(workflow, /--dart-define=ALABER_PRODUCTION_RELEASE=true/);
  assert.doesNotMatch(workflow, /run:.*\$\{\{\s*inputs\.api_base_url/);
  assert.match(workflow, /alaber-apk-preview/);
  assert.match(workflow, /alaber-apk-production/);
  assert.match(workflow, /Scan preview Web and APK artifacts/);
  assert.match(workflow, /Scan production Web and APK artifacts/);
  assert.match(workflow, /check-production-artifacts\.mjs --web-dir build\/web --apk release-artifacts\/android-production/);
  assert.match(workflow, /staging\.example\.invalid/);
  const quality = readFileSync(resolve(root, '.github/workflows/quality.yml'), 'utf8');
  assert.match(quality, /check-clean-product-source\.mjs/);
  assert.doesNotMatch(quality, /npm test|flutter test|flutter build/);
  // R96 removed the ALABER_RELEASES_APPROVED gate (commit 384598ea); the workflow contract no longer carries it.
});

test('Gradle selects owner signing for protected production or explicit offline candidate, debug otherwise', () => {
  const gradle = readFileSync(resolve(root, 'app/android/app/build.gradle.kts'), 'utf8');
  assert.match(gradle, /ALABER_PRODUCTION_RELEASE/);
  assert.match(gradle, /create\("alaberProduction"\)/);
  assert.match(gradle, /val ownerSigning = productionRelease \|\| ownerCandidateSigning/);
  assert.match(gradle, /require\(!ownerCandidateSigning \|\| \(offlineReviewBuild && !productionRelease\)\)/);
  assert.match(gradle, /signingConfigs\.getByName\(if \(ownerSigning\) "alaberProduction" else "debug"\)/);
  assert.match(gradle, /if \(ownerSigning\) \{/);
  assert.match(gradle, /val keystorePath = requiredSigningValue\("ALABER_ANDROID_KEYSTORE_FILE"\)/);
  assert.match(gradle, /require\(file\(keystorePath\).isFile\)/);
  assert.match(gradle, /storeFile = file\(keystorePath\)/);
  assert.match(gradle, /ALABER_ANDROID_KEYSTORE_PASSWORD/);
});

test('offline review shares the unified package id and cannot be a production release', () => {
  const gradle = readFileSync(resolve(root, 'app/android/app/build.gradle.kts'), 'utf8');
  assert.match(gradle, /offlineReviewBuild = System\.getenv\("ALABER_OFFLINE_REVIEW"\) == "true"/);
  assert.match(gradle, /require\(!\(productionRelease && offlineReviewBuild\)\)/);
  assert.match(gradle, /applicationId = "com\.alaber\.app"/);
  assert.equal(gradle.match(/applicationId\s*=/g)?.length, 1);
  assertReleasePackageIdentity(gradle);
});

// The existing host probe is debug-only, not a production package rename.
// Remove only its exact guarded block, then reject suffixes everywhere else.
function assertReleasePackageIdentity(gradle) {
  const debugOnlyProbe = /debug\s*\{\s*if \(mobileHostPin\.isNotEmpty\(\) && offlineReviewBuild && !productionRelease\) \{\s*applicationIdSuffix = "\.hostprobe"\s*\}\s*\}/g;
  const permitted = [...gradle.matchAll(debugOnlyProbe)];
  assert.ok(permitted.length <= 1, 'at most one guarded debug probe');
  assert.doesNotMatch(gradle.replace(debugOnlyProbe, ''), /applicationIdSuffix/);
}

test('package identity guard rejects release suffixes and weakened debug guards', () => {
  const gradle = readFileSync(resolve(root, 'app/android/app/build.gradle.kts'), 'utf8');
  assertReleasePackageIdentity(gradle);
  assert.throws(() => assertReleasePackageIdentity(
    gradle.replace('release {', 'release { applicationIdSuffix = ".unsafe";')));
  assert.throws(() => assertReleasePackageIdentity(
    gradle.replace('&& !productionRelease) {', ') {')));
  assert.throws(() => assertReleasePackageIdentity(
    gradle.replace('applicationIdSuffix = ".hostprobe"', 'applicationIdSuffix = ".other"')));
});

test('local offline v7a workflow uses loopback, locks Dio, and packages only armeabi-v7a', () => {
  const workflow = readFileSync(
    resolve(root, '.github/workflows/android-local-offline-v7a.yml'),
    'utf8',
  );
  const session = readFileSync(
    resolve(root, 'app/lib/core/session/session_providers.dart'),
    'utf8',
  );
  assert.match(workflow, /ALABER_OFFLINE_REVIEW: 'true'/);
  assert.match(workflow, /--target-platform android-arm/);
  assert.match(workflow, /API_BASE_URL=http:\/\/127\.0\.0\.1:3000\/v1/);
  assert.match(workflow, /--dart-define=LOCAL_OFFLINE_REVIEW=true/);
  assert.match(workflow, /lib\/armeabi-v7a\/libapp\.so/);
  assert.match(workflow, /-name '\*\.apk'.*wc -l\).* -eq 1/s);
  assert.match(session, /if \(localOfflineReview \|\|/);
});


test('legacy release entry delegates to the canonical protected workflow without deleting APK outputs', () => {
  const legacy = readFileSync(resolve(root, '.github/workflows/release-build.yml'), 'utf8');
  const canonical = readFileSync(resolve(root, '.github/workflows/flutter-build.yml'), 'utf8');
  assert.match(canonical, /workflow_call:/);
  assert.match(legacy, /uses: \.\/\.github\/workflows\/flutter-build\.yml/);
  assert.match(legacy, /production_release: true/);
  assert.match(legacy, /secrets: inherit/);
  assert.doesNotMatch(legacy, /alaber\.surge\.sh|rm -rf|flutter build/);
});
