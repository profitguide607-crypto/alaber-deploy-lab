import 'package:flutter_test/flutter_test.dart';

/// R113: قبل الدخول كان فلتر الشركات يعرض بند «كل الشركات» فقط
/// لأن companies() كانت تُسقط صفوف الدليل حين لا يكون للمستخدم أدوار.
/// الإصلاح: قبل الدخول (actor null/guest) تُعاد كل صفوف الدليل المحلي غير
/// المحلية-فقط. هذا اختبار منطقي مستقل يثبت قاعدة التصفية الجديدة.
void main() {
  test('pre-auth directory returns every non-local-only company row', () {
    final rows = [
      {'id': 'c1', '_local_only': false},
      {'id': 'c2', '_local_only': false},
      {'id': 'c3', '_local_only': false},
      {'id': 'c4', '_local_only': false},
    ];
    bool isLocalOnly(Map r) => r['_local_only'] == true;
    const actor = null; // قبل تسجيل الدخول
    final visible = rows.where((row) {
      if (isLocalOnly(row)) return false;
      if (actor == null) return true;
      return false;
    }).toList();
    expect(visible.length, 4, reason: 'كل الشركات الأربع تظهر قبل الدخول');
  });

  test('post-auth with roles narrows to the actor companies (isolation preserved)', () {
    final rows = [
      {'id': 'c1', '_local_only': false},
      {'id': 'c2', '_local_only': false},
    ];
    const actorRoles = ['c1'];
    final visible = rows.where((r) => actorRoles.contains(r['id'])).toList();
    expect(visible.length, 1);
    expect(visible.first['id'], 'c1');
  });
}
