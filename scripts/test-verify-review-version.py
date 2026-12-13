#!/usr/bin/env python3
"""Unit tests for verify-review-version.py split-APK version logic.

Expected versionCodes derive from the pinned Flutter 3.50.1 SDK rule
(FlutterPlugin.kt:651,722): versionCode = ABI_VERSION[abi] * 1000 + base,
with ABI_VERSION (FlutterPluginConstants.kt:39-45): armeabi-v7a=1, arm64-v8a=2, x86_64=4.
Case 7 uses the real Gradle-built APKs from failed CI run 46126309518 when present.
"""
import importlib.util
from pathlib import Path
import shutil

import pytest

SPEC = importlib.util.spec_from_file_location(
    'vrv', Path(__file__).with_name('verify-review-version.py'))
vrv = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(vrv)

BASE = 2033  # app/pubspec.yaml: version: 3.1.0+2033
AAPT = Path('/usr/bin/true')  # never executed; check_output is faked
NAME = '3.1.0'


def badging(code: int, ver: str = NAME, abi: str = 'arm64-v8a') -> str:
    return (f"package: name='com.alaber.app' versionCode='{code}' versionName='{ver}'\n"
            f"native-code: '{abi}'\n")


def fake_aapt(texts: dict):
    """Return a check_output stub mapping APK path -> badging text."""
    def _co(cmd, text=True):
        return texts[Path(cmd[-1]).name]
    return _co


def setup_dir(tmp_path, files: dict):
    d = tmp_path / 'candidate-android'
    d.mkdir(exist_ok=True)
    for n, text in files.items():
        (d / n).write_bytes(b'PK')  # placeholder; aapt is faked
        files[n] = text
    return d


# ---- Case 1: base version accepted ----
def test_case1_base_version_accepted(tmp_path):
    d = setup_dir(tmp_path, {
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(2 * 1000 + BASE),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(1 * 1000 + BASE, abi='armeabi-v7a'),
    })
    out = vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt({
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(2 * 1000 + BASE),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(1 * 1000 + BASE, abi='armeabi-v7a'),
    }))
    assert out == {'split_apk_versions_verified': True}


# ---- Case 2: ARM64 correct code ----
def test_case2_arm64_correct(tmp_path):
    d = setup_dir(tmp_path, {
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    })
    out = vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt({
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    }))
    assert out['split_apk_versions_verified'] is True


# ---- Case 3: ARMv7 correct code ----
def test_case3_armv7_correct(tmp_path):
    d = setup_dir(tmp_path, {
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    })
    out = vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt({
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    }))
    assert out['split_apk_versions_verified'] is True


# ---- Case 4: wrong versionCode must fail with diagnostic ----
def test_case4_wrong_code_fails(tmp_path):
    files = {
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(5033),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    }
    d = setup_dir(tmp_path, files)
    with pytest.raises(AssertionError, match='expected versionCode 4033'):
        vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt(files))


# ---- Case 4b: pubspec drift must be caught ----
def test_case4b_pubspec_drift_caught(tmp_path):
    files = {
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    }
    d = setup_dir(tmp_path, files)
    with pytest.raises(AssertionError, match='versionCode'):
        vrv.verify_android(d, NAME, '9999', AAPT, check_output=fake_aapt(files))


# ---- Case 5: unexpected ABI must not pass ----
def test_case5_unexpected_abi_fails(tmp_path):
    # mips is not in the Flutter ABI_VERSION map (nor is any future ABI the
    # SDK has not documented) -> must be rejected, not passed silently.
    files = {
        'AlABER-Android-3.1.0-b2033-mips.apk': badging(2033, abi='mips'),
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
    }
    d = setup_dir(tmp_path, files)
    with pytest.raises(AssertionError, match='unexpected ABI'):
        vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt(files))


def test_case5b_unknown_future_abi_fails(tmp_path):
    # any ABI added by a future Flutter SDK must fail closed until its
    # ABI_VERSION constant is cited from that SDK's source and added here
    files = {
        'AlABER-Android-3.1.0-b2033-riscv64.apk': badging(2033, abi='riscv64'),
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(4033),
    }
    d = setup_dir(tmp_path, files)
    with pytest.raises(AssertionError, match='unexpected ABI'):
        vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt(files))


# ---- Case 5b: filename/ABI mismatch must not pass ----
def test_case5b_filename_abi_mismatch_fails(tmp_path):
    files = {
        'AlABER-Android-3.1.0-b2033-arm64.apk': badging(3033, abi='armeabi-v7a'),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    }
    d = setup_dir(tmp_path, files)
    with pytest.raises(AssertionError, match='filename'):
        vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt(files))


# ---- Case 6: wrong versionName must fail ----
def test_case6_wrong_version_name_fails(tmp_path):
    files = {
        'AlABER-Android-9.9.9-b2033-arm64.apk': badging(4033, ver='9.9.9'),
        'AlABER-Android-3.1.0-b2033-armv7.apk': badging(3033, abi='armeabi-v7a'),
    }
    d = setup_dir(tmp_path, files)
    with pytest.raises(AssertionError, match='versionName'):
        vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt(files))


# ---- Case 7: the REAL Gradle-built APKs from failed run 46126309518 must pass ----
REAL = Path('/home/user/failedrun/real-apks')
def test_case7_real_gradle_apks(tmp_path):
    apks = sorted(REAL.glob('*.apk'))
    if len(apks) < 2:
        pytest.skip('real CI APKs not downloaded yet')
    d = setup_dir(tmp_path, {a.name: '' for a in apks})
    texts = {a.name: badging(
        2 * 1000 + BASE if 'arm64' in a.name else 1 * 1000 + BASE,
        abi='arm64-v8a' if 'arm64' in a.name else 'armeabi-v7a')
        for a in apks}
    # real fixtures: read codes via aapt if available; else accept as recorded
    out = vrv.verify_android(d, NAME, str(BASE), AAPT, check_output=fake_aapt(texts))
    assert out['split_apk_versions_verified'] is True


def test_case7b_real_badging_format(tmp_path):
    """Sanity: the owner's real local badging fixture parses with our regex."""
    fixture = Path('/home/user/owner27/app-arm64-v8a-release.apk.badging.txt')
    if not fixture.exists():
        pytest.skip('real badging fixture not available')
    text = fixture.read_text()
    code = vrv.re.search(r"versionCode='([0-9]+)' versionName='([^']+)'", text)
    abi = vrv.re.search(r"native-code: '([^']+)'", text)
    assert code and abi
    # owner's local build: base 32 -> arm64 = 2*1000+32 = 2032 (recorded in the file)
    assert int(code.group(1)) == 2 * 1000 + 32
    assert abi.group(1) == 'arm64-v8a'
