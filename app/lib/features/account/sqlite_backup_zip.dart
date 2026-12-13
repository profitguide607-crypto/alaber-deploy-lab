import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Parse metadata before reading members. Stored entries only: no decompression,
/// extraction to disk, symlink evaluation, or silently merged duplicate names.
Map<String, ArchiveFile> decodeStoredBackupZip(
  Uint8List bytes, {
  required int maxBytes,
  required int databaseLimit,
  required int imageLimit,
}) {
  try {
    _preflightStoredZip(bytes, maxBytes);
    final directory = ZipDirectory()..read(InputMemoryStream(bytes));
    if (directory.fileHeaders.length < 2 ||
        directory.fileHeaders.length > 2002 ||
        directory.numberOfThisDisk != 0 ||
        directory.diskWithTheStartOfTheCentralDirectory != 0 ||
        directory.totalCentralDirectoryEntries !=
            directory.fileHeaders.length) {
      throw const FormatException('عدد ملفات النسخة أو بنية ZIP غير صالحة');
    }
    final entries = <String, ArchiveFile>{};
    var total = 0;
    for (final header in directory.fileHeaders) {
      final name = header.filename;
      final member = header.file;
      final mode = (header.externalFileAttributes >> 16) & 0xf000;
      final validName =
          name == 'business.sqlite' ||
          name == 'manifest.json' ||
          RegExp(r'^images/[a-f0-9]{64}\.(png|jpeg|webp|gif)$').hasMatch(name);
      if (!validName ||
          entries.containsKey(name) ||
          member == null ||
          (mode != 0 && mode != 0x8000) ||
          header.compressionMethod != 0 ||
          member.compressionMethod != CompressionType.none ||
          (header.generalPurposeBitFlag & 1) != 0 ||
          (member.flags & 1) != 0 ||
          member.filename != name ||
          header.compressedSize != header.uncompressedSize ||
          header.uncompressedSize <= 0) {
        throw const FormatException('ملفات النسخة غير آمنة أو مكررة أو مضغوطة');
      }
      final limit = name == 'business.sqlite'
          ? databaseLimit
          : name == 'manifest.json'
          ? 1024 * 1024
          : imageLimit;
      total += header.uncompressedSize;
      if (header.uncompressedSize > limit || total > maxBytes) {
        throw const FormatException('حجم محتويات النسخة يتجاوز الحد الآمن');
      }
      final content = member.getStream(decompress: false).toUint8List();
      if (content.length != header.uncompressedSize ||
          getCrc32(content) != header.crc32) {
        throw const FormatException('فشل تحقق حجم أو سلامة ملف النسخة');
      }
      entries[name] = ArchiveFile.bytes(name, content);
    }
    return entries;
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('حزمة ZIP غير صالحة أو ناقصة');
  }
}

// Reject unbounded entry counts/ZIP64 before the library allocates member objects.
void _preflightStoredZip(Uint8List bytes, int maxBytes) {
  if (bytes.length < 22 || bytes.length > maxBytes) {
    throw const FormatException('حجم ZIP غير صالح');
  }
  final data = ByteData.sublistView(bytes);
  int u16(int at) => data.getUint16(at, Endian.little);
  int u32(int at) => data.getUint32(at, Endian.little);
  final end = bytes.length - 22;
  final count = u16(end + 10);
  final offset = u32(end + 16);
  if (u32(end) != 0x06054b50 ||
      u16(end + 4) != 0 ||
      u16(end + 6) != 0 ||
      u16(end + 8) != count ||
      count < 2 ||
      count > 2002 ||
      u16(end + 20) != 0 ||
      offset + u32(end + 12) != end) {
    throw const FormatException('بنية ZIP غير مدعومة');
  }
  var cursor = offset;
  var total = 0;
  for (var i = 0; i < count; i++) {
    if (cursor + 46 > end || u32(cursor) != 0x02014b50) {
      throw const FormatException('دليل ZIP ناقص');
    }
    final size = u32(cursor + 24);
    final nameLength = u16(cursor + 28);
    final extraLength = u16(cursor + 30);
    final commentLength = u16(cursor + 32);
    final local = u32(cursor + 42);
    total += size;
    if (u16(cursor + 10) != 0 ||
        (u16(cursor + 8) & 1) != 0 ||
        size != u32(cursor + 20) ||
        size <= 0 ||
        total > maxBytes ||
        nameLength == 0 ||
        nameLength > 256 ||
        extraLength > 1024 ||
        commentLength != 0 ||
        u16(cursor + 34) != 0 ||
        local + 30 > offset ||
        u32(local) != 0x04034b50 ||
        u16(local + 8) != 0 ||
        (u16(local + 6) & 1) != 0 ||
        local + 30 + u16(local + 26) + u16(local + 28) + size > offset) {
      throw const FormatException('ملف ZIP يتجاوز القيود الآمنة');
    }
    cursor += 46 + nameLength + extraLength + commentLength;
    if (cursor > end) throw const FormatException('دليل ZIP غير صالح');
  }
  if (cursor != end) {
    throw const FormatException('دليل ZIP يحتوي ملفات غير مسجلة');
  }
}
