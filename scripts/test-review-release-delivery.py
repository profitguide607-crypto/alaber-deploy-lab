#!/usr/bin/env python3
"""File/HTTP-contract mocks only. No real GitHub calls, database or transactions."""
import hashlib
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('delivery', Path(__file__).with_name('review-release-delivery.py'))
delivery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(delivery)


class DeliveryChecks(unittest.TestCase):
    def test_identical_asset_is_reused_without_upload(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / 'safe.zip'
            file.write_bytes(b'verified fixture')
            asset = {'name': file.name, 'digest': 'sha256:' + hashlib.sha256(file.read_bytes()).hexdigest()}
            with patch.object(delivery, 'call', side_effect=AssertionError('No network')):
                self.assertEqual(delivery.upload({'draft': True, 'assets': [asset]}, file), asset)

    def test_different_asset_cannot_be_overwritten(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / 'safe.zip'
            file.write_bytes(b'verified fixture')
            with patch.object(delivery, 'call', side_effect=AssertionError('No network')):
                with self.assertRaisesRegex(AssertionError, 'Never overwrite'):
                    delivery.upload({'draft': True, 'assets': [{'name': file.name, 'digest': 'wrong'}]}, file)

    def test_uploaded_digest_must_match_actual_bytes(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / 'safe.zip'
            file.write_bytes(b'verified fixture')
            with patch.object(delivery, 'call', return_value={'digest': 'sha256:wrong', 'size': file.stat().st_size}):
                with self.assertRaises(AssertionError):
                    delivery.upload({'draft': True, 'assets': [], 'upload_url': 'https://uploads.github.com/repos/owner/repo/releases/1/assets{?name}'}, file)

    def test_published_release_cannot_receive_new_assets(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / 'safe.zip'
            file.write_bytes(b'verified fixture')
            with self.assertRaisesRegex(AssertionError, 'Do not append'):
                delivery.upload({'draft': False, 'assets': []}, file)

    def test_incomplete_backup_is_not_published(self):
        with patch('sys.argv', ['delivery', 'publish']), \
             patch.object(delivery, 'source', return_value=('a' * 40, '3.1.0', '59', 'review')), \
             patch.object(delivery, 'release', return_value={'draft': True, 'assets': []}), \
             patch.object(delivery, 'call', side_effect=AssertionError('No network')):
            with self.assertRaisesRegex(AssertionError, 'incomplete backups'):
                delivery.main()

    def test_existing_release_must_match_source_and_be_prerelease(self):
        with patch.object(delivery, 'call', return_value=[{'tag_name': 'review', 'target_commitish': 'b' * 40, 'prerelease': True}]):
            with self.assertRaises(AssertionError):
                delivery.release('review', 'a' * 40)
        with patch.object(delivery, 'call', return_value=[{'tag_name': 'review', 'target_commitish': 'a' * 40, 'prerelease': False}]):
            with self.assertRaises(AssertionError):
                delivery.release('review', 'a' * 40)

    def test_fixed_release_id_is_used_for_all_parallel_jobs(self):
        value = {'id': 123, 'tag_name': 'review', 'target_commitish': 'a' * 40, 'prerelease': True}
        with patch.dict(os.environ, {'REVIEW_RELEASE_ID': '123'}), patch.object(delivery, 'call', return_value=value) as api:
            self.assertEqual(delivery.release('review', 'a' * 40), value)
            api.assert_called_once_with('GET', '/releases/123')

    def test_draft_is_found_by_enumeration_without_creation(self):
        value = {'id': 123, 'tag_name': 'review', 'target_commitish': 'a' * 40, 'prerelease': True, 'draft': True}
        with patch.dict(os.environ, {}, clear=True), patch.object(delivery, 'call', return_value=[value]) as api:
            self.assertEqual(delivery.release('review', 'a' * 40), value)
            self.assertEqual(api.call_count, 1)

    def test_ambiguous_drafts_are_not_silently_selected_or_duplicated(self):
        value = {'tag_name': 'review', 'target_commitish': 'a' * 40, 'prerelease': True}
        with patch.dict(os.environ, {}, clear=True), patch.object(delivery, 'call', return_value=[value, value]):
            with self.assertRaisesRegex(AssertionError, 'Ambiguous drafts'):
                delivery.release('review', 'a' * 40)


if __name__ == '__main__':
    unittest.main(verbosity=2)
