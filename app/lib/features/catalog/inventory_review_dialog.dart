import 'package:flutter/material.dart';

import 'inventory_review_snapshot.dart';

/// Pure read-only presentation. Close is the only action: no release/retry API.
class InventoryReviewDialog extends StatelessWidget {
  const InventoryReviewDialog({
    super.key,
    required this.snapshot,
    required this.current,
    this.arabic = true,
  });
  final InventoryReviewSnapshot snapshot;
  final bool current, arabic;
  String text(String ar, String en) => arabic ? ar : en;

  String kind(InventoryReviewKind value) => switch (value) {
    InventoryReviewKind.attempt => text(
      'حجز مفتاح أصلي',
      'Original-key reservation',
    ),
    InventoryReviewKind.outbox => text(
      'عملية مزامنة غير محسومة',
      'Unsettled outbox operation',
    ),
    InventoryReviewKind.draft => text(
      'مسودة محلية غير مرحلة',
      'Unposted local draft',
    ),
  };
  String state(InventoryReviewState value) => switch (value) {
    InventoryReviewState.held => text('تحتاج مراجعة', 'Review required'),
    InventoryReviewState.responseVerified => text(
      'رد مطابق مسجل — ليس قبولًا تشغيليًا',
      'Matching reply recorded — not operational acceptance',
    ),
    InventoryReviewState.pending => text('معلقة', 'Pending'),
    InventoryReviewState.sending => text('قيد الإرسال', 'Sending'),
    InventoryReviewState.conflict => text('تعارض', 'Conflict'),
    InventoryReviewState.failed => text('فشل مسجل', 'Recorded failure'),
    InventoryReviewState.deadLetter => text(
      'متوقفة للمراجعة',
      'Held for review',
    ),
    InventoryReviewState.unposted => text('غير مرحلة', 'Unposted'),
    InventoryReviewState.unknown => text('حالة غير معتمدة', 'Unverified state'),
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      text(
        'مراجعة محاولات المخزون — للقراءة فقط',
        'Inventory attempts — read only',
      ),
    ),
    content: SizedBox(
      width: 680,
      height: 420,
      child: !current
          ? Text(
              text(
                'تغير السياق؛ أُخفيت التفاصيل. أغلق وأعد الفتح من الشركة والجلسة الحاليتين.',
                'Context changed; details hidden. Close and reopen from the current company and session.',
              ),
            )
          : ListView(
              children: [
                Text(
                  text(
                    'لقطة محلية فقط. لا تؤكد ترحيلًا أو رصيدًا أو وصول مال، ولا ترفع حظرًا. لا حذف ولا إعادة إرسال ولا تبديل للمفتاح.',
                    'Local snapshot only. Not proof of posting, balance or money received; no hold release, deletion, resend or key replacement.',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  snapshot.blocked
                      ? text(
                          'يوجد مانع مراجعة؛ الحجز الأصلي باقٍ.',
                          'A review barrier exists; the original reservation remains.',
                        )
                      : text(
                          'لم يظهر مانع في اللقطة المقروءة؛ هذا ليس تفويضًا بإرسال أو اعتماد مصالحة.',
                          'No barrier observed in this snapshot; not permission to send or approve reconciliation.',
                        ),
                ),
                const SizedBox(height: 12),
                Text(
                  text(
                    'تُعرض مفاتيح محاولتك ذات النطاق المؤكد فقط. البيانات القديمة والملتبسة ومحاولات المستخدمين الآخرين لا تُنسب إليك. غياب التفاصيل لا يثبت غياب العمليات.',
                    'Only your scope-verified attempt keys are shown. Legacy, ambiguous and other-user records are not attributed to you. Missing details do not prove missing operations.',
                  ),
                ),
                if (snapshot.entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      text(
                        'لا تفاصيل مصرح بعرضها في هذه اللقطة.',
                        'No authorized details in this snapshot.',
                      ),
                    ),
                  ),
                for (final row in snapshot.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kind(row.kind),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(state(row.state)),
                        Text(
                          row.key,
                          textDirection: TextDirection.ltr,
                          softWrap: true,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          text('إغلاق دون تغيير الحالة', 'Close without changing state'),
        ),
      ),
    ],
  );
}
