#!/usr/bin/env python3
"""Pure cryptographic tests; no application, account or database is opened."""
import base64,hashlib,json,pathlib,subprocess,sys,tempfile,unittest
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives import serialization
VERIFY=pathlib.Path(__file__).with_name('verify-owner-envelope.py')
class EnvelopeTests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.root=pathlib.Path(self.tmp.name);self.key=Ed25519PrivateKey.generate();pub=self.key.public_key().public_bytes(serialization.Encoding.Raw,serialization.PublicFormat.Raw)
  self.trust={'algorithm':'Ed25519','keyId':'test-only','publicKeyBase64':base64.b64encode(pub).decode()};(self.root/'trust.json').write_text(json.dumps(self.trust));(self.root/'artifact.bin').write_bytes(b'test fixture only')
  b=(self.root/'artifact.bin').read_bytes();self.row={'product':'alaber-b2b','protocol':'alaber-update-manifest-v1','artifacts':[{'file':'artifact.bin','bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}]}
 def tearDown(self):self.tmp.cleanup()
 def sign(self,row):
  p=json.dumps(row).encode();return {'keyId':'test-only','payload':base64.b64encode(p).decode(),'signature':base64.b64encode(self.key.sign(p)).decode()}
 def invoke(self,e):
  (self.root/'signed.json').write_text(json.dumps(e));return subprocess.run([sys.executable,str(VERIFY),'--trust',str(self.root/'trust.json'),'--document',str(self.root/'signed.json'),'--artifacts',str(self.root)],capture_output=True).returncode
 def test_valid_inventory(self):self.assertEqual(self.invoke(self.sign(self.row)),0)
 def test_tampered_payload(self):
  e=self.sign(self.row);e['payload']=base64.b64encode(b'{}').decode();self.assertNotEqual(self.invoke(e),0)
 def test_wrong_key_id(self):
  e=self.sign(self.row);e['keyId']='foreign';self.assertNotEqual(self.invoke(e),0)
 def test_artifact_changed(self):
  e=self.sign(self.row);(self.root/'artifact.bin').write_bytes(b'changed');self.assertNotEqual(self.invoke(e),0)
 def test_traversal_rejected(self):
  self.row['artifacts'][0]['file']='../artifact.bin';self.assertNotEqual(self.invoke(self.sign(self.row)),0)
 def test_wrong_product(self):
  self.row['product']='foreign';self.assertNotEqual(self.invoke(self.sign(self.row)),0)
if __name__=='__main__':unittest.main(verbosity=2)
