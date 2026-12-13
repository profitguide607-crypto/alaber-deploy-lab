from pathlib import Path
import json,base64,hashlib,io,zipfile,sqlite3
from argon2.low_level import hash_secret_raw,Type
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
O=Path('/home/user/round17-closure');data=(O/'workspace-R17.alabersqlite').read_bytes();e=json.loads(data)
pw=Path('/home/user/r17-private/SQLite-backup-password.txt').read_text().strip().encode()
b64=lambda k:base64.b64decode(e[k])
key=hash_secret_raw(pw,b64('salt'),time_cost=e['iterations'],memory_cost=e['memoryKiB'],parallelism=e['parallelism'],hash_len=32,type=Type.ID,version=19)
clear=AESGCM(key).decrypt(b64('nonce'),b64('cipherText')+b64('tag'),b'AlABER local business backup v1')
with zipfile.ZipFile(io.BytesIO(clear)) as z:
 assert z.testzip() is None
 names=z.namelist();assert len(names)==len(set(names))
 m=json.loads(z.read('manifest.json'));sql=z.read('business.sqlite');assert sql.startswith(b'SQLite format 3\0')
 assert hashlib.sha256(sql).hexdigest()==m['database']['sha256']
 for img in m['images']:
  payload=z.read(img['name']);assert hashlib.sha256(payload).hexdigest()==img['sha256'] and len(payload)==img['bytes']
 assert m['externalMediaCount']==0
 db=sqlite3.connect(':memory:');db.deserialize(sql);assert db.execute('pragma integrity_check').fetchall()==[('ok',)]
 tables=[row[0] for row in db.execute("select name from sqlite_master where type='table'")]
 schema={t:[r[1] for r in db.execute('pragma table_info('+t+')')] for t in tables}
 result={'encrypted_file_sha256':hashlib.sha256(data).hexdigest(),'encrypted_file_bytes':len(data),'AES_GCM_authenticated':True,'Argon2id_parameters':{k:e[k] for k in ['memoryKiB','iterations','parallelism']},'zip_crc_verified':True,'database_sha256':m['database']['sha256'],'SQLite_header_verified':True,'SQLite_integrity_check':'ok','images_count':len(m['images']),'external_images_count':0,'image_digests_verified':True,'file_password_saved_separately':True,'password_in_logs_or_source':False,'manifest':m,'schema':schema}
 (O/'backup-integrity.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps({k:v for k,v in result.items() if k not in ['manifest','schema']},indent=2));print('TABLES',schema)
