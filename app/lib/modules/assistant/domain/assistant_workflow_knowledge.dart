import 'assistant_contracts.dart';
import 'assistant_intent.dart';

List<AssistantRecord> assistantWorkflowKnowledge(
  AssistantScope scope,
  AssistantIntent intent,
) {
  if (!scope.usable ||
      scope.guest ||
      !scope.permissions.contains('screen:order-management') ||
      ![
        AssistantIntent.approval,
        AssistantIntent.payment,
        AssistantIntent.delivery,
        AssistantIntent.reports,
      ].contains(intent)) {
    return const [];
  }
  return [
    AssistantRecord(
      id: 'guide:order-workflow-v3',
      company: scope.company,
      kind: AssistantRecordKind.guide,
      approved: true,
      title: 'دورة الطلب والتحصيل وعضوية العميل',
      text: 'راجع الطلب ووافق بصلاحيتك، ثم اختر المحصل والموصل وحساب التحصيل حسب العملية، وأكمل التجهيز ثم الشحن. انتظر تأكيد الاستلام من العميل. تحصيل قيمة المشتريات يتم من شاشة التحصيل المختصة، ولا تعد الموافقة أو إثبات التحويل أو تأكيد الاستلام سند دفع. النقد يحتاج سندًا معتمدًا، والتحويل يحتاج مراجعة إثباته، والآجل يحتاج أهلية ائتمان معتمدة. افتح حسابات العملاء لكشف الحساب؛ المديونية والتحصيل من شاشة التحصيل، والطلبات من تقاريرها القائمة. العضوية تخص حساب عميل موثق وتستخدم النوع النقدي أو الآجل الموجود، ولا تمنح ائتمانًا أو خصمًا تلقائيًا. كلمة المرور من شاشة حسابي ولا تُرسل كلمة افتراضية.',
    ),
  ];
}
