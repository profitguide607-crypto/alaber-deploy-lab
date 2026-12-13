part of 'local_data_management_screen.dart';

class _ManagementBody extends StatelessWidget {
  const _ManagementBody({
    required this.database,
    required this.canManage,
    required this.busy,
    required this.onBackup,
    required this.onRestore,
    required this.onCompanyProfileExport,
    required this.onCompanyProfileRestore,
    required this.onCompanyRecoveryExport,
    required this.onPortableCompanyExport,
    required this.onCompanyRecoveryRestore,
    required this.missingRecoveryTargets,
    required this.onMissingRecovery,
    required this.onReset,
    required this.onReview,
    required this.onRestoreReview,
  });

  final LocalDatabase database;
  final bool canManage;
  final bool busy;
  final VoidCallback onBackup;
  final VoidCallback onRestore;
  final VoidCallback? onCompanyProfileExport;
  final VoidCallback? onCompanyProfileRestore;
  final VoidCallback? onCompanyRecoveryExport;
  final VoidCallback? onPortableCompanyExport;
  final VoidCallback? onCompanyRecoveryRestore;
  final List<String> missingRecoveryTargets;
  final ValueChanged<String> onMissingRecovery;
  final VoidCallback onReset;
  final VoidCallback onReview;
  final VoidCallback onRestoreReview;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Text(
        'إدارة آمنة لمساحة العمل على هذا الجهاز',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      Text('على هذا الجهاز', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      const Text(
        'نسخة SQLite والتصفير يشملان جميع الشركات في مساحة العمل على هذا الجهاز. اختيار شركة لا يغيّر نطاق نسخة SQLite. هذه الإجراءات متاحة لمالك مساحة العمل فقط.',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 20),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.lock_outline),
                title: Text('نسخة احتياطية مشفّرة'),
                subtitle: Text('الحماية محفوظة تلقائيًا على جهازك.'),
              ),
              const Text('للبيانات والصور. الاستعادة على هذا الجهاز فقط.'),
              const SizedBox(height: 12),
              BackupActionButtons(
                enabled: canManage && !busy,
                onExport: onBackup,
                onImport: onRestore,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      if (canManage) ...[
        const Text(
          'نسخة تعريف الشركة المختارة فقط — لا تشمل الأرصدة أو المعاملات أو الصور.',
        ),
        OutlinedButton(
          onPressed: busy ? null : onCompanyProfileExport,
          child: const Text('تصدير تعريف الشركة'),
        ),
        OutlinedButton(
          onPressed: busy ? null : onCompanyProfileRestore,
          child: const Text('استعادة تعريف الشركة'),
        ),
        const SizedBox(height: 16),
      ],
      if (canManage && onCompanyRecoveryExport != null) ...[
        const Text(
          'تصدير الشركة لقاعدة جديدة يتحقق من المراجع المدعومة قبل الحفظ. لا يحل محل النسخة الشاملة.',
        ),
        OutlinedButton(
          onPressed: busy ? null : onPortableCompanyExport,
          child: const Text('تصدير الشركة لاستعادتها في قاعدة جديدة'),
        ),
        const Text('استرداد السجلات المفقودة على التثبيت نفسه:'),
        OutlinedButton(
          onPressed: busy ? null : onCompanyRecoveryExport,
          child: const Text('حفظ ملف استرداد الشركة'),
        ),
        OutlinedButton(
          onPressed: busy ? null : onCompanyRecoveryRestore,
          child: const Text('استرداد السجلات المفقودة للشركة'),
        ),
        const SizedBox(height: 16),
      ],
      if (canManage && missingRecoveryTargets.isNotEmpty) ...[
        const Text('شركات مفقودة لها ملف موثّق على هذا التثبيت'),
        for (final id in missingRecoveryTargets)
          ListTile(
            title: Text(id),
            subtitle: const Text('استرداد سجل الشركة وسجلاتها المفقودة'),
            trailing: const Icon(Icons.restore),
            onTap: busy ? null : () => onMissingRecovery(id),
          ),
      ],
      if (database.requiresRestoreReview)
        const ListTile(
          leading: Icon(Icons.sync_disabled),
          title: Text('المزامنة معلقة بعد الاستعادة أو التصفير'),
          subtitle: Text(
            'لا ترسل بيانات تجربة مستعادة إلى خادم حقيقي. يلزم مراجعة الربط وهوية مساحة العمل قبل إعادة الاتصال.',
          ),
        ),
      if (database.requiresRestoreReview && canManage)
        OutlinedButton.icon(
          onPressed: !busy ? onRestoreReview : null,
          icon: const Icon(Icons.policy_outlined),
          label: const Text('مراجعة حظر المزامنة'),
        ),
      OutlinedButton.icon(
        onPressed: canManage && !busy ? onReview : null,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('مراجعة آثار تجربة سابقة'),
      ),
      const SizedBox(height: 16),
      Card(
        color: Theme.of(context).colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_sweep_outlined),
                title: Text('تصفير جميع بيانات الأعمال المحلية'),
                subtitle: Text(
                  'يمسح بيانات الأعمال وoutbox والتعارضات وcache ويحافظ على الإعدادات ومعرّف الجهاز.',
                ),
              ),
              FilledButton.icon(
                onPressed: canManage && !busy ? onReset : null,
                icon: busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.restart_alt),
                label: Text(busy ? 'جارٍ التنفيذ…' : 'تصفير بعد نسخة محفوظة'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text('تعذر فتح قاعدة البيانات المحلية: $error'),
    ),
  );
}
