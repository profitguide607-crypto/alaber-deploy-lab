#!/usr/bin/env python3
"""Read-only packaging/manifest contracts; no application database or business test."""
import hashlib, importlib.util, tempfile, unittest, zipfile
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location('mobile_packager',Path(__file__).with_name('prepare-mobile-host.py'))
mobile=importlib.util.module_from_spec(spec);spec.loader.exec_module(mobile)
ROOT=Path(__file__).resolve().parents[1]

class MobilePackagingChecks(unittest.TestCase):
    def test_full_not_lite_runtime_is_exactly_pinned(self):
        self.assertIn('v24.20.0-0/nodejs-mobile-android-24.20.0-0.zip',mobile.ASSET)
        self.assertNotIn('lite',mobile.ASSET);self.assertEqual(len(mobile.ASSET_SHA),64)
        self.assertEqual(len(mobile.LICENSE_SHA),64)
    def test_path_traversal_and_windows_names_rejected(self):
        for value in ['', '/absolute', '../bad', 'a/../b', 'a//b', 'a\\b']:
            self.assertFalse(mobile.safe_name(value),value)
    def test_tampered_runtime_rejected_before_extraction(self):
        with tempfile.TemporaryDirectory()as temp:
            p=Path(temp)/'archive.zip';p.write_bytes(b'not verified runtime')
            with self.assertRaisesRegex(ValueError,'digest_mismatch'):mobile.extract_runtime(p,Path(temp)/'out',['x86_64'])
            self.assertFalse((Path(temp)/'out').exists())
    def test_duplicate_and_symlink_entries_rejected(self):
        for symbolic in [False,True]:
            with self.subTest(symbolic=symbolic),tempfile.TemporaryDirectory()as temp:
                p=Path(temp)/'archive.zip'
                with zipfile.ZipFile(p,'w')as z:
                    if symbolic:
                        x=zipfile.ZipInfo('include/node/node.h');x.external_attr=(0o120777<<16);z.writestr(x,'/outside')
                    else:
                        z.writestr('include/node/node.h','one');z.writestr('include/node/node.h','two')
                with patch.object(mobile,'ASSET_SHA',hashlib.sha256(p.read_bytes()).hexdigest()):
                    with self.assertRaisesRegex(ValueError,'unsafe_runtime_archive'):mobile.extract_runtime(p,Path(temp)/'out',['x86_64'])
    def test_missing_abi_rejected(self):
        with tempfile.TemporaryDirectory()as temp:
            p=Path(temp)/'archive.zip'
            with zipfile.ZipFile(p,'w')as z:z.writestr('include/node/node.h','header')
            with patch.object(mobile,'ASSET_SHA',hashlib.sha256(p.read_bytes()).hexdigest()):
                with self.assertRaisesRegex(ValueError,'incomplete_mobile_runtime'):mobile.extract_runtime(p,Path(temp)/'out',['x86_64'])
    def test_service_is_non_exported_separate_process(self):
        text=(ROOT/'app/android/app/src/main/AndroidManifest.xml').read_text()
        self.assertIn('android:exported="false"',text);self.assertIn('android:process=":alaber_host"',text)
        self.assertIn('android:stopWithTask="true"',text)
    def test_only_loopback_has_cleartext_exception(self):
        text=(ROOT/'app/android/app/src/main/res/xml/alaber_network_security.xml').read_text()
        self.assertIn('base-config cleartextTrafficPermitted="false"',text)
        self.assertIn('127.0.0.1',text);self.assertNotIn('192.168.',text)
    def test_mobile_entry_does_not_remove_quarantine(self):
        text=(ROOT/'server/scripts/mobile-host-entry.mjs').read_text()
        self.assertIn("EMBEDDED_AUTHORITY_ACCEPTED: 'false'",text)
        self.assertIn("HOST: '127.0.0.1'",text)
        self.assertIn("createRequire(import.meta.url)",text)
        self.assertIn("('../dist/main.js')",text)
    def test_node24_cpp_entrypoint_uses_cpp20(self):
        text=(ROOT/'app/android/app/CMakeLists.txt').read_text()
        self.assertIn('set(CMAKE_CXX_STANDARD 20)',text)
    def test_debug_probe_cannot_replace_the_real_app(self):
        text=(ROOT/'app/android/app/build.gradle.kts').read_text()
        self.assertIn('applicationIdSuffix = ".hostprobe"',text)
        self.assertIn('require(!(productionRelease && mobileHostPin.isNotEmpty()))',text)
        runner=(ROOT/'scripts/probe-mobile-host-local.sh').read_text()
        self.assertNotIn('adb uninstall',runner)
        self.assertNotIn('adb shell pm clear',runner)
    def test_trusted_android_anchor_is_canonical_but_child_paths_stay_strict(self):
        bundle=(ROOT/'app/android/app/src/main/kotlin/com/alaber/app/MobileHostBundle.kt').read_text()
        service=(ROOT/'app/android/app/src/main/kotlin/com/alaber/app/MobileHostService.kt').read_text()
        self.assertIn('context.noBackupFilesDir.canonicalFile',bundle)
        self.assertIn('File(noBackupFilesDir.canonicalFile,',service)
        self.assertIn('file.canonicalPath == file.absolutePath',bundle)
        self.assertIn('data.absolutePath == data.canonicalPath',service)
        self.assertIn('.put("stage", stage).put("failureClass", failure)',service)
        self.assertNotIn('error.message',service)
        self.assertNotIn('error.stackTrace',service)
    def test_split_apk_keeps_ndk_filters_outside_flutter_split_path(self):
        text=(ROOT/'app/android/app/build.gradle.kts').read_text()
        guard='if (project.findProperty("split-per-abi")?.toString() != "true")'
        self.assertIn(guard,text)
        block=text[text.index(guard):text.index('applicationId = "com.alaber.app"')]
        self.assertLess(block.index('abiFilters.clear()'),block.index('abiFilters.addAll('))
        self.assertIn('File(it, "libnode.so").isFile',block)
    def test_probe_is_manual_and_metadata_only(self):
        text=(ROOT/'.github/workflows/mobile-host-probe.yml').read_text()
        self.assertIn('workflow_dispatch:',text)
        self.assertIn("vars.ALABER_CANDIDATES_APPROVED == 'true'",text)
        self.assertIn('MobileHostRuntimeTest',text)
        self.assertNotIn('ALABER_PRODUCTION_RELEASE',text)
        self.assertNotIn('pull_request:',text)

if __name__=='__main__':unittest.main()
