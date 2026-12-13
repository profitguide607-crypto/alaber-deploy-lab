const catalogUploadMaxBytes = 4 * 1024 * 1024;
const catalogUploadMimeTypes = {'image/jpeg', 'image/png', 'image/webp'};

/// Signature sniffing, not a full image decoder or decompression-bomb audit.
void validateCatalogImageBytes(List<int> bytes, String mimeType) {
  bool starts(List<int> signature, [int offset = 0]) =>
      bytes.length >= offset + signature.length &&
      signature.asMap().entries.every((e) => bytes[offset + e.key] == e.value);
  final valid = switch (mimeType) {
    'image/jpeg' => starts([255, 216, 255]),
    'image/png' => starts([137, 80, 78, 71, 13, 10, 26, 10]),
    'image/webp' => starts([82, 73, 70, 70]) && starts([87, 69, 66, 80], 8),
    _ => false,
  };
  if (!valid || bytes.length < 16 || bytes.length > catalogUploadMaxBytes) {
    throw const FormatException('invalid_catalogue_image_signature_or_size');
  }
}

/// Validate the existing server session contract. This is not cryptographic
/// proof of storage ownership/signing; storage provider authorization is separate.
class CatalogUploadSession {
  CatalogUploadSession._(
    this.uploadUrl,
    this.publicUrl,
    this.storageKey,
    this.expiresAt,
  );
  final Uri uploadUrl, publicUrl;
  final String storageKey;
  final DateTime expiresAt;

  factory CatalogUploadSession.parse(
    Map<String, dynamic> row, {
    required String companyId,
    required String productId,
    required String mimeType,
    required int byteSize,
    String? scopePrefix,
  }) {
    final now = DateTime.now().toUtc();
    final identity = RegExp(r'^[A-Za-z0-9:_.-]{1,160}$');
    final prefix = scopePrefix ?? 'catalog/$companyId/$productId/';
    final validPrefix =
        scopePrefix == null ||
        ['logo', 'bank', 'wallet'].any(
          (purpose) =>
              prefix == 'company-media/$companyId/$purpose/$productId/' &&
              (purpose != 'logo' || productId == companyId),
        );
    if (!identity.hasMatch(companyId) ||
        !identity.hasMatch(productId) ||
        !validPrefix ||
        !catalogUploadMimeTypes.contains(mimeType) ||
        byteSize < 16 ||
        byteSize > catalogUploadMaxBytes ||
        row['method'] != 'PUT') {
      throw const FormatException('invalid_catalog_upload_session');
    }
    final key = row['storageKey'];
    final maximum = row['maxBytes'];
    final expires = DateTime.tryParse('${row['expiresAt'] ?? ''}');
    if (key is! String ||
        key.length > 255 ||
        !key.startsWith(prefix) ||
        !RegExp(r'^[A-Za-z0-9/_:.\-]+$').hasMatch(key) ||
        key.length == prefix.length ||
        key
            .split('/')
            .any((part) => part.isEmpty || part == '.' || part == '..') ||
        maximum is! num ||
        !maximum.isFinite ||
        maximum < byteSize ||
        maximum > catalogUploadMaxBytes ||
        maximum != maximum.toInt() ||
        expires == null ||
        !expires.isAfter(now) ||
        expires.isAfter(now.add(const Duration(minutes: 10)))) {
      throw const FormatException('invalid_catalog_upload_scope_or_expiry');
    }
    final headers = row['headers'];
    if (headers is! Map ||
        headers.length != 1 ||
        headers.entries.any(
          (e) =>
              '${e.key}'.toLowerCase() != 'content-type' || e.value != mimeType,
        )) {
      throw const FormatException('unsupported_catalog_upload_headers');
    }
    return CatalogUploadSession._(
      _url(row['uploadUrl'], key),
      _url(row['publicUrl'], key, public: true),
      key,
      expires,
    );
  }

  static Uri _url(Object? value, String key, {bool public = false}) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (value is! String ||
        value.trim() != value ||
        RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(value) ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (public && uri.hasQuery) ||
        uri.hasFragment ||
        !('/${uri.pathSegments.join('/')}').endsWith('/$key')) {
      throw const FormatException('invalid_catalog_upload_url');
    }
    return uri;
  }

  void assertUnexpired() {
    if (!expiresAt.isAfter(DateTime.now().toUtc())) {
      throw const FormatException('catalog_upload_session_expired');
    }
  }
}

/// Sanitized errors never retain a signed URL, query, headers or request body.
class CatalogUploadUnavailable implements Exception {
  const CatalogUploadUnavailable();
  @override
  String toString() => 'تعذر الاتصال بخدمة رفع الصور؛ يمكن حفظ الصورة محلياً';
}

class CatalogUploadRejected implements Exception {
  const CatalogUploadRejected();
  @override
  String toString() => 'رفضت خدمة التخزين رفع الصورة؛ راجع إعدادات التخزين';
}
