import '../../core/localization/app_strings.dart';

extension ReportExportStrings on AppStrings {
  String get exportCsv => _t('تصدير CSV', 'Export CSV');
  String get reportExported =>
      _t('تم حفظ التقرير بصيغة CSV', 'CSV report saved');
  String get reportExportCancelled =>
      _t('أُلغي حفظ الملف', 'File save was cancelled');
  String get reportExportError =>
      _t('تعذر تصدير التقرير', 'Could not export the report');
  String _t(String arabic, String english) => isArabic ? arabic : english;
}
