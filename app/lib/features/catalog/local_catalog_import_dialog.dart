import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'catalog_write_repository.dart';
import 'local_catalog_export.dart';
import 'engine/catalog_engine_models.dart';
import 'engine/catalog_engine_repository.dart';
import 'local_catalog_import_plan.dart';

class LocalCatalogImportDialog extends ConsumerStatefulWidget {
  const LocalCatalogImportDialog({
    super.key,
    required this.company,
    required this.repository,
    required this.onChanged,
  });
  final String company;
  final CatalogEngineRepository repository;
  final VoidCallback onChanged;
  @override
  ConsumerState<LocalCatalogImportDialog> createState() => _ImportState();
}

class _ImportState extends ConsumerState<LocalCatalogImportDialog> {
  LocalCatalogImportPlan? _plan;
  List<CatalogEngineDraft> _drafts = [];
  String? _sheet;
  String? _notice;
  bool _busy = false, _finished = false, _skipExisting = false;
  late final Object? _actor = ref.read(sessionProvider).asData?.value;
  bool _current() =>
      mounted &&
      identical(_actor, ref.read(sessionProvider).asData?.value) &&
      widget.company == ref.read(selectedCompanyProvider) &&
      identical(
        widget.repository.store.database,
        ref.read(localDatabaseProvider).asData?.value,
      ) &&
      !widget.repository.store.database.isClosed;

  Future<void> _choose() async {
    if (_busy || !_current()) return;
    setState(() => _busy = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Catalog / photos',
            extensions: ['zip', 'xlsx', 'csv'],
          ),
        ],
      );
      if (file == null || !_current()) return;
      if (await file.length() > LocalCatalogImportPlan.maxFileBytes) {
        throw const FormatException('حجم الملف أكبر من الحد المسموح');
      }
      final plan = LocalCatalogImportPlan.open(
        file.name,
        await file.readAsBytes(),
      );
      if (!_current()) return;
      if (plan.sheets.isEmpty) throw const FormatException('لا يوجد ملف أصناف');
      setState(() {
        _plan = plan;
        _sheet = plan.sheets.length == 1 ? plan.sheets.single : null;
        _drafts = [];
        _notice = null;
        _finished = false;
      });
      if (_sheet != null) await _preview(_sheet!);
    } on FormatException catch (e) {
      if (mounted) setState(() => _notice = e.message);
    } catch (_) {
      if (mounted) setState(() => _notice = 'تعذر فحص الملف؛ لم تُكتب بيانات.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview(String sheet) async {
    setState(() {
      _busy = true;
      _drafts = [];
      _notice = null;
      _sheet = sheet;
    });
    try {
      final owner = widget.repository.store.get('company', widget.company);
      final currency =
          '${owner?['functional_currency'] ?? owner?['currency'] ?? ''}';
      final rows = await _plan!.drafts(sheet, widget.company, currency);
      if (_current() && sheet == _sheet) setState(() => _drafts = rows);
    } on FormatException catch (e) {
      if (mounted) setState(() => _notice = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _notice = 'تعذر إعداد المعاينة؛ لم يبدأ الاستيراد.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || _finished || _drafts.isEmpty || !_current()) return;
    setState(() => _busy = true);
    try {
      final saved = await ref
          .read(catalogWriteRepositoryProvider)
          .importDrafts(
            widget.repository,
            _drafts,
            skipExisting: _skipExisting,
          );
      if (!_current()) return;
      setState(() {
        _finished = true;
        _notice =
            'حُفظ $saved منتج كمسودات وصورها المحلية. لا كميات أو قيود. '
            'راجع التصنيفات واربط المستودع قبل النشر أو الاستلام.';
      });
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice =
              'لم يكتمل الحفظ. راجع تكرار الرموز والشركة والصلاحيات، ثم أعد المعاينة. '
              'لا إعادة إرسال تلقائية ولا استبدال لمنتجات قائمة.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    if (_busy || !_current()) return;
    setState(() => _busy = true);
    try {
      final products = widget.repository.products(companyId: widget.company);
      final bytes = await exportLocalCatalog(products);
      if (!_current()) return;
      final location = await getSaveLocation(
        suggestedName: 'catalog-with-images.zip',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'ZIP', extensions: ['zip']),
        ],
      );
      if (location == null || !_current()) return;
      await XFile.fromData(
        Uint8List.fromList(bytes),
        name: 'catalog-with-images.zip',
        mimeType: 'application/zip',
      ).saveTo(location.path);
      if (_current()) {
        setState(
          () => _notice =
              'تم تجهيز ملف Excel وصور الغلاف. هذا ليس نسخة أرصدة أو معاملات.',
        );
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _notice = e.message);
    } catch (_) {
      if (mounted) setState(() => _notice = 'تعذر تصدير الكتالوج.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('استيراد أصناف وصور محلية'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'يُحفظ تعريف الصنف للشركة الحالية دون اشتراط مستودع. '
                'لا يُنشئ الاستيراد أرصدة أو أسعار صرف أو حركات مالية. '
                'للصور اختر ZIP يحتوي CSV أو Excel وصورًا بأسماء رموز الأصناف. '
                'صور Excel المضمنة ليست مصدرًا تلقائيًا للصور.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _busy ? null : _choose,
                icon: const Icon(Icons.folder_open),
                label: const Text('اختيار ملف'),
              ),
              if (_plan != null)
                DropdownButtonFormField<String>(
                  initialValue: _sheet,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'ملف الشركة داخل الحزمة',
                  ),
                  items: [
                    for (final name in _plan!.sheets)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: _busy || _finished
                      ? null
                      : (v) {
                          if (v != null) _preview(v);
                        },
                ),
              if (_drafts.isNotEmpty) ...[
                Text(
                  '${_drafts.length} منتج · '
                  '${_drafts.where((d) => d.images.isNotEmpty).length} صورة غلاف',
                ),
                const Text(
                  'تُحفظ مراجع التصنيفات الأصلية للمراجعة، ولا تُنسب إلى تصنيفات غير مثبتة.',
                ),
                CheckboxListTile(
                  value: _skipExisting,
                  dense: true,
                  title: const Text(
                    'تجاوز الرموز الموجودة في هذه الشركة دون تعديلها',
                  ),
                  onChanged: _busy || _finished
                      ? null
                      : (v) => setState(() => _skipExisting = v == true),
                ),
                for (final draft in _drafts.take(5))
                  ListTile(
                    dense: true,
                    title: Text(draft.nameAr),
                    subtitle: Text(draft.sku),
                  ),
              ],
              if (_notice != null)
                Semantics(liveRegion: true, child: Text(_notice!)),
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _export,
          icon: const Icon(Icons.download_outlined),
          label: const Text('تصدير Excel والصور'),
        ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
        FilledButton(
          onPressed: _busy || _finished || _drafts.isEmpty ? null : _save,
          child: const Text('حفظ المسودات والصور'),
        ),
      ],
    ),
  );
}
