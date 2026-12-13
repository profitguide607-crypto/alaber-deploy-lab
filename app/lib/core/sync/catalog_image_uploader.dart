import 'dart:typed_data';

/// Injected by the application composition root. The sync core never creates
/// its own unauthenticated HTTP storage client or bypasses repository fences.
typedef CatalogImageUploader = Future<Map<String, dynamic>> Function(
  String companyId,
  String productId,
  String fileName,
  String mimeType,
  Uint8List bytes,
);
