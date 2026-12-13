import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/customers/customer_referral_engine.dart';
import 'package:app/modules/messaging/infrastructure/chat_media_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;

  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(type: 'company', id: 'a', payload: {'id': 'a', 'local_only': true});
  });

  group('ChatMediaStore — فصل الوسائط عن القاعدة', () {
    test('يحفظ الملف على الجهاز ومرجعاً فقط في القاعدة (وبلا تكرار)', () async {
      final tmp = await Directory.systemTemp.createTemp('chatmedia');
      final media = ChatMediaStore(store, baseDir: tmp.path);
      final bytes = Uint8List.fromList(List.generate(1024, (i) => i % 256));
      final row = await media.putMedia(
        bytes,
        roomId: 'room-1',
        mime: 'image/png',
        ext: 'png',
      );
      // الملف موجود فعلياً على جهاز الاختبار
      expect(File('${row['path']}').existsSync(), isTrue,
          reason: 'الوسيط يجب أن يكون ملفاً حقيقياً على الجهاز');
      // القاعدة تحمل مرجعاً فقط (بصمة + مسار) وليس البايتات
      final dbRow = store.get('message_media', '${row['id']}');
      expect(dbRow, isNotNull);
      expect((dbRow!['size'] as num).toInt(), 1024);
      expect(dbRow.containsKey('data'), isFalse,
          reason: 'لا بايتات في القاعدة — مرجع فقط');
      // إلغاء التكرار بالبصمة
      final again = await media.putMedia(bytes, roomId: 'room-1');
      expect('${again['id']}', '${row['id']}');
      await tmp.delete(recursive: true);
    });

    test('readMedia يقرأ من الجهاز عبر مرجع القاعدة', () async {
      final tmp = await Directory.systemTemp.createTemp('chatmedia');
      final media = ChatMediaStore(store, baseDir: tmp.path);
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final row = await media.putMedia(bytes, roomId: 'r2');
      final read = await media.readMedia('${row['id']}');
      expect(read, isNotNull);
      expect(read!.length, 5);
      await tmp.delete(recursive: true);
    });

    test('clearRoom يحذف الرسائل ووسائط الجهاز ويحفظ سجل التدقيق', () async {
      final tmp = await Directory.systemTemp.createTemp('chatmedia');
      final media = ChatMediaStore(store, baseDir: tmp.path);
      final row = await media.putMedia(
        Uint8List.fromList([9, 9, 9]),
        roomId: 'room-x',
      );
      final path = '${row['path']}';
      store.put(
        type: 'message_text',
        id: 'm1',
        payload: {'room_id': 'room-x', 'body': 'hi'},
      );
      store.put(
        type: 'chat_audit',
        id: 'audit-1',
        payload: {'actor': 'u', 'action': 'send', 'subject': 'room-x'},
      );
      final result = media.clearRoom('room-x');
      expect(result.messages, 1);
      expect(result.media, 1);
      expect(File(path).existsSync(), isFalse,
          reason: 'ملف الوسائط يُحذف من الجهاز عند التفريغ');
      expect(store.get('message_text', 'm1'), isNull);
      expect(store.get('chat_audit', 'audit-1'), isNotNull,
          reason: 'سجل التدقيق لا يُمس أبداً');
      await tmp.delete(recursive: true);
    });
  });

  group('CustomerReferralEngine — الدعوات والعمولات', () {
    test('تطبيع الهاتف: +967/967/0 البادئات', () {
      expect(CustomerReferralEngine.normalizePhone('+967 771 234 567'),
          '771234567');
      expect(CustomerReferralEngine.normalizePhone('967-771-234-567'),
          '771234567');
      expect(CustomerReferralEngine.normalizePhone('0771234567'), '771234567');
      expect(CustomerReferralEngine.normalizePhone('771234567'), '771234567');
    });

    test('الميزة مطفية افتراضياً: الدعوة تُرفض REFERRALS_DISABLED', () {
      final engine = CustomerReferralEngine(db);
      expect(
        () => engine.invite(
          companyId: 'a',
          referrerCustomerId: 'cust-1',
          referrerName: 'مُحيل',
          inviteeName: 'مدعو',
          inviteePhone: '771234567',
        ),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'msg', 'REFERRALS_DISABLED')),
      );
    });

    test('دعوة صالحة → منع تكرار الهاتف → قبول الانضمام يُسجل زائراً pending',
        () {
      final engine = CustomerReferralEngine(db, referralsEnabled: true);
      final inv = engine.invite(
        companyId: 'a',
        referrerCustomerId: 'cust-1',
        referrerName: 'مُحيل',
        inviteeName: 'مدعو جديد',
        inviteePhone: '+967 771 234 567',
      );
      expect(inv['state'], 'invited');
      expect(inv['invitee_phone'], '771234567');
      // منع التكرار
      expect(
        () => engine.invite(
          companyId: 'a',
          referrerCustomerId: 'cust-1',
          referrerName: 'مُحيل',
          inviteeName: 'نفس الرقم',
          inviteePhone: '771234567',
        ),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'msg', 'PHONE_ALREADY_INVITED')),
      );
      // رفض هاتف غير صالح
      expect(
        () => engine.invite(
          companyId: 'a',
          referrerCustomerId: 'cust-1',
          referrerName: 'مُحيل',
          inviteeName: 'مدعو',
          inviteePhone: '123',
        ),
        throwsA(isA<StateError>().having((e) => e.message, 'msg', 'PHONE_INVALID')),
      );
      // قبول الانضمام → طلب تسجيل pending في محرك العملاء (زائر)
      final joined = engine.acceptJoin(inviteId: '${inv['id']}', companyId: 'a');
      expect(joined['state'], 'joined');
      final submissionId = '${joined['submission_id']}';
      expect(submissionId, isNotEmpty);
      final sub = store.get('customer_admin_submission', submissionId);
      expect(sub, isNotNull);
      expect(sub!['state'], 'pending');
      expect(sub['tier'], 'visitor');
      expect(sub['requested_by'], 'referral:cust-1');
      // تقرير الإحالة
      final report = engine.referralReport('a');
      expect(report['total_invites'], 1);
      expect((report['by_state'] as Map)['joined'], 1);
    });

    test('استيراد جهات دليل الهاتف: يدعو الصالحة ويتخطى المكررة', () {
      final engine = CustomerReferralEngine(db, referralsEnabled: true);
      final r = engine.inviteFromContacts(
        companyId: 'a',
        referrerCustomerId: 'cust-1',
        referrerName: 'مُحيل',
        contacts: [
          (name: 'صالح', phone: '771000001'),
          (name: 'مكرر', phone: '771000001'),
          (name: 'غير صالح', phone: '12'),
        ],
      );
      expect(r.invited, 1);
      expect(r.skipped, 2);
    });

    test('العمولات خلف العلم فقط', () {
      final off = CustomerReferralEngine(db);
      expect(
        () => off.recordCommission(
          companyId: 'a',
          referrerCustomerId: 'c1',
          amountMinor: 100,
          currency: 'YER',
          reason: 'sale',
        ),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'msg', 'REFERRALS_DISABLED')),
      );
      final on = CustomerReferralEngine(db, referralsEnabled: true);
      final c = on.recordCommission(
        companyId: 'a',
        referrerCustomerId: 'c1',
        amountMinor: 100,
        currency: 'YER',
        reason: 'sale',
      );
      expect(c['state'], 'accrued');
    });
  });
}
