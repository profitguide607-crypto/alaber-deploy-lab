import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

Future<bool> saveInvoiceFile({
  required List<int> bytes,
  required bool thermal,
}) async {
  final extension = thermal ? 'escpos' : 'pdf';
  final fileName = 'invoice.$extension';
  final typeGroup = XTypeGroup(
    label: thermal ? 'ESC/POS' : 'PDF',
    extensions: [extension],
  );
  final location = await getSaveLocation(
    suggestedName: fileName,
    acceptedTypeGroups: [typeGroup],
  );
  if (location == null) return false;
  final file = XFile.fromData(
    Uint8List.fromList(bytes),
    name: fileName,
    mimeType: thermal ? 'application/vnd.alaber.escpos' : 'application/pdf',
  );
  await file.saveTo(location.path);
  return true;
}
