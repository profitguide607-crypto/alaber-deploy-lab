import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/authorization/bulk_permissions.dart';

void main() {
  const all = <String>['screen:pos', 'screen:catalog', 'screen:reports', 'screen:users'];

  test('تفعيل الكل يمنح كل الصلاحيات', () {
    final r = bulkSetPermissions(all, <String>['screen:pos'], enable: true);
    // ignore: avoid_print
    print('ENABLE_ALL=$r');
    expect(r.length, 4);
    expect(r.containsAll(all), isTrue);
    expect(allPermissionsEnabled(all, r), isTrue);
  });

  test('تعطيل الكل يزيل صلاحيات هذه الشاشة ويحفظ صلاحيات أخرى', () {
    final r = bulkSetPermissions(
      all,
      <String>['screen:pos', 'screen:catalog', 'ledger:post'],
      enable: false,
    );
    // ignore: avoid_print
    print('DISABLE_ALL=$r');
    expect(r, <String>{'ledger:post'}, reason: 'صلاحية خارج هذه القائمة لا تُمسّ');
    expect(allPermissionsEnabled(all, r), isFalse);
  });

  test('عدّاد التقدم صحيح', () {
    // ignore: avoid_print
    print('PROGRESS=${permissionsProgress(all, <String>['screen:pos', 'screen:reports'])}');
    expect(permissionsProgress(all, <String>['screen:pos', 'screen:reports']), '2 / 4');
  });
}
