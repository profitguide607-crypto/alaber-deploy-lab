/// تفعيل الكل / تعطيل الكل لصلاحيات مستخدم داخل شركة واحدة.
/// دالة خالصة: لا واجهة ولا شبكة، فتُختبر مباشرة وتُستعمل من أي شاشة.
library;

/// [allPermissions] القائمة الكاملة المتاحة لهذه الشاشة،
/// [current] ما يملكه المستخدم الآن، [enable] تفعيل أو تعطيل.
/// القاعدة: لا تخلط صلاحيات شركتين — المدخل والمخرج لشركة واحدة فقط.
Set<String> bulkSetPermissions(
  Iterable<String> allPermissions,
  Iterable<String> current, {
  required bool enable,
}) {
  if (enable) return allPermissions.toSet();
  final Set<String> keep = current.toSet()..removeAll(allPermissions);
  return keep;
}

/// هل كل الصلاحيات مفعّلة؟ يُستعمل لحالة الزر (مفعّل بالكامل أم لا).
bool allPermissionsEnabled(
  Iterable<String> allPermissions,
  Iterable<String> current,
) {
  final Set<String> all = allPermissions.toSet();
  return all.isNotEmpty && all.difference(current.toSet()).isEmpty;
}

/// كم صلاحية مفعّلة من الكل — لعرض «12 / 34».
String permissionsProgress(
  Iterable<String> allPermissions,
  Iterable<String> current,
) {
  final Set<String> all = allPermissions.toSet();
  final int on = all.intersection(current.toSet()).length;
  return '$on / ${all.length}';
}
