import 'package:flutter_test/flutter_test.dart';

/// قفل سياسة التهيئة: تُحفظ مرة واحدة؛ أي حفظ لاحق يتطلب وضع التعديل الصريح.
void main() {
  test('first save always allowed, second save blocked until edit mode', () {
    var savedOnce = false, editing = false;
    bool canSave() => !savedOnce || editing;
    // أول حفظ: مسموح
    expect(canSave(), true);
    savedOnce = true;
    // حفظ ثانٍ دون تعديل: ممنوع
    expect(canSave(), false);
    // زر «تعديل» يفتح وضع التعديل فيُسمح الحفظ ويُسجَّل
    editing = true;
    expect(canSave(), true);
    editing = false;
    expect(canSave(), false);
  });
}
