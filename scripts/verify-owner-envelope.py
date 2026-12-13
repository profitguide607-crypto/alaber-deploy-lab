#!/usr/bin/env python3
"""Offline verification only. pip install cryptography. Never installs updates."""
import argparse,base64,hashlib,json,pathlib
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
p=argparse.ArgumentParser();p.add_argument('--trust',required=True);p.add_argument('--document',required=True);p.add_argument('--artifacts');a=p.parse_args()
f=pathlib.Path(a.document)
if f.stat().st_size>1000000:raise SystemExit('Document exceeds verification limit')
e=json.loads(f.read_text());trust=json.loads(pathlib.Path(a.trust).read_text())
if set(e)!={'keyId','payload','signature'}or e['keyId']!=trust['keyId']or trust['algorithm']!='Ed25519':raise SystemExit('Untrusted envelope')
payload=base64.b64decode(e['payload'],validate=True);sig=base64.b64decode(e['signature'],validate=True);key=Ed25519PublicKey.from_public_bytes(base64.b64decode(trust['publicKeyBase64'],validate=True));key.verify(sig,payload);row=json.loads(payload)
if row.get('product')!='alaber-b2b':raise SystemExit('Wrong product')
if a.artifacts:
 if row.get('protocol')!='alaber-update-manifest-v1':raise SystemExit('Not an update inventory')
 root=pathlib.Path(a.artifacts).resolve()
 for x in row['artifacts']:
  name=x['file']
  if not isinstance(name,str)or pathlib.Path(name).name!=name or name in ['.','..']:raise SystemExit('Unsafe artifact name')
  artifact=root/name
  if artifact.is_symlink()or not artifact.is_file()or artifact.stat().st_size!=x['bytes']or hashlib.sha256(artifact.read_bytes()).hexdigest()!=x['sha256']:raise SystemExit('Artifact integrity mismatch: '+name)
print(json.dumps({'signatureVerified':True,'keyId':e['keyId'],'protocol':row.get('protocol'),'artifactHashesVerified':bool(a.artifacts),'productionAcceptanceGranted':False,'automaticUpdateExecuted':False},indent=2))
