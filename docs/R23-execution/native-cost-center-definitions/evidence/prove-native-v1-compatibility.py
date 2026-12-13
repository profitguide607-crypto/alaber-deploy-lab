from pathlib import Path
import os,subprocess
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');E=Path('/home/user/native-cost-center-round/evidence');BASE='a6db9b7ac9c6b9a546a5c17d4249510684fa7b9b'
source=R/'app/lib/features/account/native_definition_manifest_v1_compat_probe.dart';test=R/'app/test/core/native_center_v1_compatibility_probe_test.dart'
assert not source.exists() and not test.exists()
try:
 source.write_bytes(subprocess.check_output(['git','show',BASE+':app/lib/features/account/native_definition_manifest.dart'],cwd=R))
 test.write_text("""import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/account/native_definition_manifest.dart' as current;
import 'package:app/features/account/native_definition_manifest_v1_compat_probe.dart' as legacy;
import 'native_definition_test_support.dart';
void main(){test('v1 JSON bytes, request hash and commit command are byte-identical to preserved baseline source',()async{
 final x=NativeDefinitionFixture();try{await x.initialize();
 final m=x.mapping;
 final before=legacy.buildNativeDefinitions(x.native.scope.store,legacy.NativeDefinitionMapping(companyCodes:m.companyCodes,inventoryAccounts:m.inventoryAccounts),workspace:'a'*64,owner:'existing-owner',identityHash:'b'*64);
 final after=current.buildNativeDefinitions(x.native.scope.store,m,workspace:'a'*64,owner:'existing-owner',identityHash:'b'*64);
 expect(after.bytes,before.bytes);expect(after.hash,before.hash);expect(after.commit,before.commit);
 }finally{x.close();}
});}
""")
 with(E/'v1-baseline-compatibility.txt').open('w')as f:r=subprocess.run(['/home/user/sdk/flutter/bin/flutter','test','--no-pub','test/core/native_center_v1_compatibility_probe_test.dart'],cwd=R/'app',stdout=f,stderr=subprocess.STDOUT)
 text=(E/'v1-baseline-compatibility.txt').read_text();print(text[-650:]);assert r.returncode==0 and 'All tests passed!' in text
finally:
 source.unlink(missing_ok=True);test.unlink(missing_ok=True)
print('Temporary baseline test copies removed; legacy v1 bytes/hash/operation key preserved')
