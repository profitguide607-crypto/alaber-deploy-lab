part of 'local_data_management_screen.dart';

extension _RestoreReviewActions on _LocalDataManagementScreenState {
  Future<void> _reviewRestoreQuarantine(LocalDatabase db) async {
    await _maintenance(db, () async {
      _requireOwner(db);
      final report = db.inspectRestoreQuarantine();
      final settings = ref.read(networkSettingsProvider);
      Uri? server;
      try {
        server = Uri.tryParse(settings.effectiveApiBaseUrl);
      } catch (_) {}
      // Show only the destination host, never a URL query, userinfo or secrets.
      final host = server?.host.isNotEmpty == true ? server!.host : 'غير محدد';
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('مراجعة حظر المزامنة'),
          content: SingleChildScrollView(
            child: Text(
              'المزامنة محظورة: ${report['required'] == true ? 'نعم' : 'لا'}\n'
              'وجهة الربط المسجلة: $host\n'
              'عمليات غير معتمدة أو غير مؤكدة: ${report['pendingOrUncertain']}\n'
              'تعارضات غير محلولة: ${report['unresolvedConflicts']}\n\n'
              'هذه مراجعة محلية فقط؛ لا تتصل بالسيرفر ولا ترسل بيانات. '
              'غياب العمليات المعلقة لا يثبت أن قاعدة التجربة مطابقة للخادم. '
              'لا يسمح بإعادة الاتصال قبل اعتماد مصدر البيانات وربط الشركات والعملات '
              'ومطابقة العمليات التي ربما استلمها السيرفر قبل الصيانة. '
              'مسار الاعتماد وإعادة الاتصال غير متاح في هذه الجولة؛ سيبقى الحظر فعالاً.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق مع إبقاء الحظر'),
            ),
          ],
        ),
      );
    });
  }
}
