import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

Future<bool> saveCsvReport(String fileName, String csv) async {
  final location = await getSaveLocation(
    suggestedName: fileName,
    acceptedTypeGroups: const [
      XTypeGroup(label: 'CSV', extensions: ['csv']),
    ],
  );
  if (location == null) return false;
  final content = csv.startsWith('\uFEFF') ? csv : '\uFEFF$csv';
  final file = XFile.fromData(
    Uint8List.fromList(utf8.encode(content)),
    name: fileName,
    mimeType: 'text/csv',
  );
  await file.saveTo(location.path);
  return true;
}
