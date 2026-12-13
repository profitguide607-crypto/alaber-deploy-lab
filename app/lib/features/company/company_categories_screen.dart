import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import 'company_categories_repository.dart';
import 'category_tree_policy.dart';
import 'category_editor_dialog.dart';
import 'package:app/core/widgets/status_snack.dart';

class CompanyCategoriesScreen extends ConsumerStatefulWidget {
  const CompanyCategoriesScreen({super.key});
  @override
  ConsumerState<CompanyCategoriesScreen> createState() =>
      _CompanyCategoriesScreenState();
}

class _CompanyCategoriesScreenState
    extends ConsumerState<CompanyCategoriesScreen> {
  bool _busy = false;
  bool _stale = false;
  bool _presented = false;
  String? _error;
  void _refresh(String company) {
    ref.invalidate(companyCategorySnapshotProvider(company));
    ref.invalidate(categoriesProvider);
  }

  bool _current(
    CompanyCategorySnapshot view,
    Object? actor,
    Object? database,
  ) =>
      mounted &&
      !_stale &&
      actor != null &&
      database != null &&
      ref.read(selectedCompanyProvider) == view.company &&
      identical(actor, ref.read(sessionProvider).asData?.value) &&
      identical(database, ref.read(localDatabaseProvider).asData?.value);

  Future<void> _edit(
    CompanyCategorySnapshot view, {
    Map<String, dynamic>? row,
  }) async {
    if (_busy || !view.writable || _stale) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final database = ref.read(localDatabaseProvider).asData?.value;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(companyCategoriesRepositoryProvider);
    try {
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CategoryEditorDialog(
          row: row,
          isCurrent: () => _current(view, actor, database),
          onSave: (name, parent) => repo.save(
            view,
            id: row?['id']?.toString(),
            expected: row == null ? null : CategoryTreePolicy.fingerprint(row),
            name: name,
            parent: parent,
          ),
        ),
      );
      if (!mounted || !_current(view, actor, database)) return;
      _refresh(view.company);
      if (saved == true) {
        showAutoSnack(context, 'تم حفظ التصنيف محليًا؛ لم يُرسل تعديل إلى خادم.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(
    CompanyCategorySnapshot view,
    Map<String, dynamic> row,
  ) async {
    if (_busy || !view.writable || _stale) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final database = ref.read(localDatabaseProvider).asData?.value;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialog) => AlertDialog(
          title: const Text('حذف التصنيف غير المستخدم؟'),
          content: const Text(
            'يُرفض الحذف عند وجود منتج أو تصنيف فرعي مرتبط. لا تُحذف المنتجات أو تُعاد نسبتها، ولا تُرسل عملية حذف سحابية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !_current(view, actor, database)) {
        return;
      }
      await ref
          .read(companyCategoriesRepositoryProvider)
          .delete(
            view,
            row['id'].toString(),
            CategoryTreePolicy.fingerprint(row),
          );
      if (!mounted || !_current(view, actor, database)) return;
      _refresh(view.company);
      showAutoSnack(context, 'حُذف التصنيف المحلي غير المرتبط؛ لم تُعدّل المنتجات.');
    } catch (_) {
      if (_current(view, actor, database)) {
        setState(
          () => _error = 'لم يُعتمد الحذف. راجع الروابط والمزامنة والصلاحيات أو أعد تحميل السجل.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final company = ref.watch(selectedCompanyProvider);
    ref.listen(selectedCompanyProvider, (previous, next) {
      if (_presented && previous != next) {
        setState(() {
          _stale = true;
          _error = 'تغيرت الشركة؛ أعد فتح الشاشة من السياق الجديد.';
        });
      }
    });
    ref.listen(localDatabaseProvider, (previous, next) {
      if (_presented &&
          !identical(previous?.asData?.value, next.asData?.value)) {
        setState(() {
          _stale = true;
          _error = 'تغيرت مساحة العمل؛ أعد فتح الشاشة.';
        });
      }
    });
    ref.listen(sessionProvider, (previous, next) {
      if (_presented && previous?.asData?.value != next.asData?.value) {
        setState(() {
          _stale = true;
          _error = 'تغيرت الجلسة؛ أعد فتح الشاشة من السياق الجديد.';
        });
      }
    });
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('تصنيفات الشركة'),
      ),
      body: _stale
          ? Center(child: Text(_error ?? 'أعد فتح الشاشة من السياق الحالي.'))
          : company == null
          ? const Center(child: Text('اختر شركة أولًا'))
          : ref
                .watch(companyCategorySnapshotProvider(company))
                .when(
                  skipLoadingOnRefresh: false,
                  skipLoadingOnReload: false,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () {
                        if (!_busy) {
                          ref.invalidate(
                            companyCategorySnapshotProvider(company),
                          );
                        }
                      },
                      child: const Text(
                        'تعذر عرض التصنيفات في النطاق المصرح به — إعادة القراءة',
                      ),
                    ),
                  ),
                  data: (view) => _contents(view),
                ),
    );
  }

  Widget _contents(CompanyCategorySnapshot view) {
    _presented = true;
    return Column(
      children: [
        if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'تُعرض السجلات ذات الشركة والهوية المثبتتين فقط؛ السجلات القديمة الملتبسة محفوظة دون نقل أو حذف.',
          ),
        ),
        if (!view.writable)
          const Text(
            'نسخة شركة سحابية للقراءة فقط؛ لا سلطة تعديل محلية مفترضة.',
          ),
        if (_busy) const LinearProgressIndicator(),
        FilledButton.icon(
          onPressed: _busy || _stale || !view.writable
              ? null
              : () => _edit(view),
          icon: const Icon(Icons.add),
          label: const Text('تصنيف جديد'),
        ),
        Expanded(
          child: view.rows.isEmpty
              ? const Center(
                  child: Text('لا توجد تصنيفات مثبتة في نطاق الشركة.'),
                )
              : ListView.separated(
                  itemCount: view.rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final row = view.rows[index];
                    final parent = row['parent_id'] ?? row['parentId'];
                    return ListTile(
                      title: Text('${row['name_ar'] ?? ''}'),
                      subtitle: Text(
                        parent == null || '$parent'.isEmpty
                            ? 'تصنيف رئيسي'
                            : 'داخل: $parent',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'تعديل',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _busy || _stale || !view.writable
                                ? null
                                : () => _edit(view, row: row),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _busy || _stale || !view.writable
                                ? null
                                : () => _delete(view, row),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
