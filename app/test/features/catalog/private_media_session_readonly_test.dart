import 'dart:typed_data';

import 'package:app/features/catalog/catalog_upload_session.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> session({String key = 'company-media/c/logo/c/object'}) =>
    {
      'method': 'PUT',
      'storageKey': key,
      'maxBytes': catalogUploadMaxBytes,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .toIso8601String(),
      'headers': {'content-type': 'image/png'},
      'uploadUrl': 'https://storage.invalid/$key?sig=never-persist-test-vector',
      'publicUrl': 'https://cdn.invalid/$key',
    };
CatalogUploadSession parse(
  Map<String, dynamic> value, {
  String company = 'c',
  String destination = 'c',
  String? prefix = 'company-media/c/logo/c/',
  int bytes = 32,
}) => CatalogUploadSession.parse(
  value,
  companyId: company,
  productId: destination,
  mimeType: 'image/png',
  byteSize: bytes,
  scopePrefix: prefix,
);

void main() {
  test('exact current scoped session parses without changing source or claiming storage proof', () {
    final raw = session(), before = Map.of(raw);
    final result = parse(raw);
    expect(result.storageKey, 'company-media/c/logo/c/object');
    expect(result.publicUrl.hasQuery, false);
    expect(raw, before);
    final compatible = parse(
      session(key: 'catalog/company.1/product.1/object.png'),
      company: 'company.1',
      destination: 'product.1',
      prefix: null,
    );
    expect(compatible.storageKey, 'catalog/company.1/product.1/object.png');
  });
  for (final field in [
    'maxBytes',
    'expiresAt',
    'method',
    'storageKey',
    'headers',
    'uploadUrl',
    'publicUrl',
  ]) {
    test('missing $field is rejected without persistence', () {
      final raw = session()..remove(field);
      expect(() => parse(raw), throwsFormatException);
    });
  }
  for (final maximum in [
    0,
    31,
    4194305,
    25000000,
    32.5,
    double.nan,
    double.infinity,
  ]) {
    test(
      'advertised storage limit $maximum cannot expand the 4MiB client boundary',
      () {
        final raw = session()..['maxBytes'] = maximum;
        expect(() => parse(raw), throwsFormatException);
      },
    );
  }
  for (final minutes in [-5, 11, 120]) {
    test('expired or overlong $minutes minute grant is rejected', () {
      final raw = session()
        ..['expiresAt'] = DateTime.now()
            .toUtc()
            .add(Duration(minutes: minutes))
            .toIso8601String();
      expect(() => parse(raw), throwsFormatException);
    });
  }
  for (final key in [
    'company-media/c/logo/c/',
    'company-media/c/logo/c/../object',
    'company-media/c/logo/c/a%2fb',
    'company-media/c/logo/c/a?sig=secret',
    'company-media/foreign/logo/c/object',
    'company-media/c/wallet/c/object',
  ]) {
    test(
      'noncanonical or foreign object key is rejected',
      () => expect(() => parse(session(key: key)), throwsFormatException),
    );
  }
  for (final prefix in [
    '',
    'company-media/foreign/logo/c/',
    'company-media/c/bank/foreign/',
    'catalog/c/c/',
  ]) {
    test(
      'caller prefix cannot bypass exact purpose and owner scope',
      () =>
          expect(() => parse(session(), prefix: prefix), throwsFormatException),
    );
  }
  for (final rawUrl in [
    'http://storage.invalid/company-media/c/logo/c/object',
    'https://user:secret@storage.invalid/company-media/c/logo/c/object',
    'https://storage.invalid/company-media/c/logo/c/object#fragment',
    ' https://storage.invalid/company-media/c/logo/c/object',
    'https://storage.invalid/company-media/foreign/logo/c/object',
  ]) {
    test('invalid storage URL yields only a sanitized validation error', () {
      final raw = session()..['uploadUrl'] = rawUrl;
      expect(() => parse(raw), throwsFormatException);
      try {
        parse(raw);
      } catch (e) {
        expect(e.toString().contains('secret'), false);
        expect(e.toString().contains('storage.invalid'), false);
      }
    });
  }
  test('public reference never keeps the signed upload query', () {
    final raw = session()
      ..['publicUrl'] =
          'https://cdn.invalid/company-media/c/logo/c/object?sig=secret';
    expect(() => parse(raw), throwsFormatException);
  });
  test('unrequested authorization headers are rejected', () {
    final raw = session()
      ..['headers'] = {'content-type': 'image/png', 'Authorization': 'secret'};
    expect(() => parse(raw), throwsFormatException);
  });
  test(
    'logo destination must be its company, not an arbitrary different identifier',
    () => expect(
      () => parse(
        session(key: 'company-media/c/logo/other/object'),
        destination: 'other',
        prefix: 'company-media/c/logo/other/',
      ),
      throwsFormatException,
    ),
  );
  for (final bytes in [0, 1, 15, catalogUploadMaxBytes + 1]) {
    test(
      'invalid encoded byte size $bytes is rejected',
      () => expect(() => parse(session(), bytes: bytes), throwsFormatException),
    );
  }
  test('expired typed session is rejected again at storage dispatch', () async {
    final raw = session()
      ..['expiresAt'] = DateTime.now()
          .toUtc()
          .add(const Duration(milliseconds: 200))
          .toIso8601String();
    final parsed = parse(raw);
    expect(parsed.expiresAt.isAfter(DateTime.now().toUtc()), true);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(parsed.assertUnexpired, throwsFormatException);
  });
  test(
    'image signature checks remain bounded and do not pretend to decode pixels',
    () {
      final png = Uint8List.fromList([
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
        ...List.filled(8, 0),
      ]);
      validateCatalogImageBytes(png, 'image/png');
      expect(
        () => validateCatalogImageBytes(png, 'image/jpeg'),
        throwsFormatException,
      );
    },
  );
}
