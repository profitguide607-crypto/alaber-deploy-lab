import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// مرجع صورة واحد يفهم ثلاثة أشكال:
/// `asset:...` لصور الحزمة، `data:image/...` لما اختاره المستخدم، و`http(s)`
/// للصور المرفوعة على خادم. لا مسار وهمي ولا صورة رمزية بديلة.
Widget catalogImage(
  String? reference, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
  Widget? fallback,
}) {
  final Widget empty =
      fallback ??
      const Center(child: Icon(Icons.image_outlined, size: 32));
  if (reference == null || reference.trim().isEmpty) return empty;
  final ref = reference.trim();
  if (ref.startsWith('asset:')) {
    return Image.asset(
      ref.substring(6),
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, _, _) => empty,
    );
  }
  if (ref.startsWith('data:')) {
    try {
      final bytes = base64Decode(ref.substring(ref.indexOf(',') + 1));
      return Image.memory(
        Uint8List.fromList(bytes),
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, _, _) => empty,
      );
    } on FormatException {
      return empty;
    }
  }
  return Image.network(
    ref,
    fit: fit,
    width: width,
    height: height,
    errorBuilder: (_, _, _) => empty,
  );
}

/// صورة مختارة: مرجعها يُخزَّن في السجل المحلي فيبقى ظاهراً بعد إعادة التشغيل
/// وبلا شبكة — لذلك تُحفظ البيانات كـ data-URI لا كمسار مؤقت.
class PickedCatalogImage {
  const PickedCatalogImage({required this.reference, required this.fileName});
  final String reference;
  final String fileName;
}

const int catalogImageMaxBytes = 1600000;

Future<List<PickedCatalogImage>> pickCatalogImages({
  bool fromCamera = false,
  bool multiple = true,
}) async {
  final picker = ImagePicker();
  final List<XFile> files;
  if (fromCamera) {
    final shot = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1200,
      imageQuality: 82,
    );
    files = shot == null ? const <XFile>[] : <XFile>[shot];
  } else if (multiple) {
    files = await picker.pickMultiImage(maxWidth: 1200, imageQuality: 82);
  } else {
    final one = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 82,
    );
    files = one == null ? const <XFile>[] : <XFile>[one];
  }
  final out = <PickedCatalogImage>[];
  for (final file in files) {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > catalogImageMaxBytes) continue;
    final mime = file.mimeType ?? _guessMime(file.name);
    out.add(
      PickedCatalogImage(
        reference: 'data:$mime;base64,${base64Encode(bytes)}',
        fileName: file.name,
      ),
    );
  }
  return out;
}

String _guessMime(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  return 'image/jpeg';
}
