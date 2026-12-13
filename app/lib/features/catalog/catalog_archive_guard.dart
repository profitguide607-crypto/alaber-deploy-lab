import 'package:archive/archive.dart';

/// Inspect headers before decompression; do not let ZipDecoder coalesce duplicate
/// names or decode a symlink body before enforcing file/expansion limits.
abstract final class CatalogArchiveGuard {
  static const maxFileBytes = 16 * 1024 * 1024;
  static const maxExpandedBytes = 64 * 1024 * 1024;

  static ZipDirectory inspect(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxFileBytes) {
      throw const FormatException('حجم الملف غير مسموح');
    }
    final directory = ZipDirectory()..read(InputMemoryStream(bytes));
    if (directory.filePosition < 0 ||
        directory.fileHeaders.isEmpty ||
        directory.fileHeaders.length > 1000 ||
        directory.numberOfThisDisk != 0 ||
        directory.diskWithTheStartOfTheCentralDirectory != 0) {
      throw const FormatException('حزمة غير صالحة أو كثيرة الملفات');
    }
    var expanded = 0;
    final names = <String>{};
    for (final header in directory.fileHeaders) {
      final name = header.filename;
      final type = (header.externalFileAttributes >> 16) & 0xf000;
      expanded += header.uncompressedSize;
      if (name.isEmpty ||
          name.length > 512 ||
          name.startsWith('/') ||
          name.contains('\\') ||
          name.contains(':') ||
          name.split('/').contains('..') ||
          name.split('/').contains('.') ||
          RegExp(r'[\x00-\x1f\x7f]').hasMatch(name) ||
          !names.add(name.toLowerCase()) ||
          type == 0xa000 ||
          ![0, 0x4000, 0x8000].contains(type) ||
          (header.generalPurposeBitFlag & 1) != 0 ||
          ![0, 8].contains(header.compressionMethod) ||
          header.uncompressedSize > maxFileBytes ||
          expanded > maxExpandedBytes ||
          header.file == null) {
        throw const FormatException('مسار أو ضغط أو حجم غير آمن داخل الحزمة');
      }
    }
    return directory;
  }

  static Map<String, List<int>> read(List<int> bytes) {
    final directory = inspect(bytes);
    final result = <String, List<int>>{};
    for (final header in directory.fileHeaders) {
      if (header.filename.endsWith('/')) continue;
      // archive 4.5.2 enforces the declared output bound while decompressing.
      final data = header.file!.getStream().toUint8List();
      if (data.length != header.uncompressedSize ||
          getCrc32(data) != header.crc32) {
        throw const FormatException('محتوى الحزمة غير مطابق أو تالف');
      }
      result[header.filename] = List.unmodifiable(data);
    }
    return Map.unmodifiable(result);
  }
}
