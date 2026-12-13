import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Pure, read-only checks. Never adopt ambiguous historical rows into a company.
abstract final class CategoryTreePolicy {
  static String saveFailure(Object error) {
    final code = error is StateError ? error.message : '';
    return switch (code) {
      'category_parent_cycle' => 'لا يمكن ربط التصنيف بنفسه أو بأحد فروعه.',
      'category_parent_scope_or_identity_invalid' => 'التصنيف الأب غير موجود أو لا يتبع الشركة الحالية. اختر أصلًا من قائمة الشركة.',
      'category_name_invalid' => 'أدخل اسم تصنيف صالحًا لا يتجاوز 160 حرفًا.',
      'category_access_denied' => 'تعذر إثبات صلاحية الحفظ للمستخدم والشركة الحالية. أعد تسجيل الدخول ثم راجع الشركة.',
      'category_context_changed' =>
        'لم يُعتمد اكتمال الحفظ. تغيرت الجلسة أو مساحة العمل؛ أعد فتح التصنيف.',
      'category_write_unverified' || 'category_mirror_write_unverified' =>
        'تعذر التحقق من حفظ التصنيف. راجع القائمة قبل أي محاولة أخرى.',
      _ => 'لم يُعتمد اكتمال الحفظ. بقيت المدخلات؛ راجع الشركة والأصل والتعارضات وقائمة التصنيفات.',
    };
  }

  static bool owned(Map row, String company) {
    final owners = [
      row['_company'],
      row['company_id'],
      row['companyId'],
    ].where((v) => v != null).toList();
    return company.isNotEmpty &&
        owners.isNotEmpty &&
        owners.every((v) => v is String && v == company);
  }

  static List<Map<String, dynamic>> visible(
    List<Map<String, dynamic>> rows,
    String company,
  ) => rows
      .where(
        (r) =>
            owned(r, company) &&
            r['id'] is String &&
            (r['id'] as String).trim().isNotEmpty &&
            rows.where((other) => other['id'] == r['id']).length == 1,
      )
      .toList();

  static String fingerprint(Map<String, dynamic> row) {
    Object? canonical(Object? value) {
      if (value is Map) {
        return SplayTreeMap<String, Object?>.from({
          for (final entry in value.entries)
            '${entry.key}': canonical(entry.value),
        });
      }
      if (value is List) return value.map(canonical).toList();
      return value;
    }

    return sha256.convert(utf8.encode(jsonEncode(canonical(row)))).toString();
  }

  static void validateParent({
    required List<Map<String, dynamic>> rows,
    required String company,
    required String id,
    required String? parent,
  }) {
    final visited = <String>{id};
    var next = parent;
    while (next != null && next.isNotEmpty) {
      if (!visited.add(next)) throw StateError('category_parent_cycle');
      final candidates = rows.where((r) => r['id'] == next).toList();
      if (candidates.length != 1 || !owned(candidates.single, company)) {
        throw StateError('category_parent_scope_or_identity_invalid');
      }
      final row = candidates.single;
      if (row['local_pending'] == true || row['local_only'] == false) {
        throw StateError('category_parent_origin_requires_review');
      }
      final a = row['parent_id'], b = row['parentId'];
      if (a != null && b != null && a != b) {
        throw StateError('category_parent_alias_conflict');
      }
      final value = a ?? b;
      if (value != null && value is! String) {
        throw StateError('category_parent_invalid');
      }
      next = value as String?;
    }
  }

  static bool referenced(Map row, String id) {
    for (final key in ['category_id', 'categoryId', 'category']) {
      final value = row[key];
      if (value == id || (value is Map && value['id'] == id)) return true;
    }
    for (final key in ['category_ids', 'categoryIds', 'categories']) {
      final values = row[key];
      if (values is List &&
          values.any((v) => v == id || (v is Map && v['id'] == id))) {
        return true;
      }
    }
    return false;
  }

  static void requireUnreferenced(
    String id,
    List<Map<String, dynamic>> categories,
    List<Map<String, dynamic>> products,
  ) {
    if (categories.any((r) => r['parent_id'] == id || r['parentId'] == id) ||
        products.any((r) => referenced(r, id))) {
      throw StateError('category_has_references');
    }
  }
}
