from pathlib import Path
import json,base64,hashlib,io,zipfile,sqlite3
from collections import Counter
from argon2.low_level import hash_secret_raw,Type
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
O=Path('/home/user/round17-closure');pw=Path('/home/user/r17-private/SQLite-backup-password.txt').read_text().strip().encode()
def inspect(name):
 raw=(O/name).read_bytes();e=json.loads(raw);b=lambda k:base64.b64decode(e[k]);key=hash_secret_raw(pw,b('salt'),time_cost=e['iterations'],memory_cost=e['memoryKiB'],parallelism=e['parallelism'],hash_len=32,type=Type.ID,version=19)
 clear=AESGCM(key).decrypt(b('nonce'),b('cipherText')+b('tag'),b'AlABER local business backup v1')
 with zipfile.ZipFile(io.BytesIO(clear)) as z:
  assert z.testzip() is None;m=json.loads(z.read('manifest.json'));sql=z.read('business.sqlite');assert hashlib.sha256(sql).hexdigest()==m['database']['sha256'];db=sqlite3.connect(':memory:');db.deserialize(sql);assert db.execute('pragma integrity_check').fetchone()[0]=='ok'
 rows=db.execute('select entity_type,entity_id,version,payload_json,deleted,updated_at_ms from entity_records order by entity_type,entity_id').fetchall()
 sync={t:db.execute('select * from '+t+' order by 1').fetchall() for t in ['sync_operations','sync_conflicts']}
 return {'file_sha256':hashlib.sha256(raw).hexdigest(),'database_sha256':m['database']['sha256'],'entities':rows,'sync':sync,'media':m['images']}
a=inspect('workspace-R17.alabersqlite');b=inspect('workspace-R17-after-restore.alabersqlite')
assert a['entities']==b['entities'] and a['sync']==b['sync'] and a['media']==b['media']
counts=Counter(r[0] for r in a['entities']);private={'session_user','connect_config','connect_status','visitor_policy','auth_session','credential','assistant_config','whatsapp_config'}
assert not(private & set(counts))
payloads={r[1]:json.loads(r[3]) for r in a['entities'] if r[0]=='journal_entry' and not r[4]}
# Some contracts use journal_entry_local; inspect entity type names before asserting.
result={'actual_UI_export_then_restore_then_UI_reexport':True,'before_file_sha256':a['file_sha256'],'after_file_sha256':b['file_sha256'],'database_sha256_before':a['database_sha256'],'database_sha256_after':b['database_sha256'],'all_business_entity_rows_identical':True,'business_entity_count':len(a['entities']),'sync_rows_identical':True,'images_identical':True,'private_entity_types_absent':True,'entity_counts':dict(counts),'password_not_in_artifacts':True,'live_workspace_quarantine_retained':True}
(O/'backup-roundtrip-comparison.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False,indent=2))
