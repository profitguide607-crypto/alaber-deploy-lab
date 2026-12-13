import 'dart:io';

import 'package:path_provider/path_provider.dart';

String nativeHostCapsuleDirectory() =>
    '${File(Platform.resolvedExecutable).parent.path}/host';
Future<String> nativeHostDataDirectory(String workspaceId) async =>
    '${(await getApplicationSupportDirectory()).path}/native-host/$workspaceId';
