import 'package:flutter/material.dart';

import '../../core/routing/unsaved_changes_guard.dart';
import 'category_tree_policy.dart';

class CategoryEditorDialog extends StatefulWidget {
  const CategoryEditorDialog({
    super.key,
    this.row,
    required this.isCurrent,
    required this.onSave,
  });
  final Map<String, dynamic>? row;
  final bool Function() isCurrent;
  final Future<void> Function(String name, String? parent) onSave;
  @override
  State<CategoryEditorDialog> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditorDialog> {
  final _form = GlobalKey<FormState>();
  final _guard = UnsavedChangesController();
  late final TextEditingController _name;
  late final TextEditingController _parent;
  bool _saving = false, _review = false, _closing = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: widget.row?['name_ar']?.toString() ?? '',
    );
    _parent = TextEditingController(
      text:
          (widget.row?['parent_id'] ?? widget.row?['parentId'])?.toString() ??
          '',
    );
    _name.addListener(_changed);
    _parent.addListener(_changed);
  }

  void _changed() {
    _guard.markDirty();
    setState(() {});
  }

  @override
  void dispose() {
    _name.removeListener(_changed);
    _parent.removeListener(_changed);
    _name.dispose();
    _parent.dispose();
    _guard.dispose();
    super.dispose();
  }

  bool _current() {
    try {
      return mounted && widget.isCurrent();
    } catch (_) {
      return false;
    }
  }

  Future<void> _close() async {
    if (_saving || _closing) return;
    _closing = true;
    try {
      if (await _guard.confirmIfNeeded(context) && mounted && !_saving) {
        Navigator.of(context).pop(false);
      }
    } finally {
      _closing = false;
    }
  }

  Future<void> _save() async {
    if (_saving || _review || _closing || !_form.currentState!.validate()) {
      return;
    }
    if (!_current()) {
      setState(() {
        _review = true;
        _message = 'تغيرت الجلسة أو الشركة؛ أعد فتح التصنيف من السياق الحالي.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await widget.onSave(
        _name.text.trim(),
        _parent.text.trim().isEmpty ? null : _parent.text.trim(),
      );
      if (!mounted) return;
      if (!_current()) throw StateError('category_context_changed');
      _guard.markClean();
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _review = true;
          _message = CategoryTreePolicy.saveFailure(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_saving && !_guard.isDirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) _close();
    },
    child: AlertDialog(
      title: Text(widget.row == null ? 'تصنيف جديد' : 'تعديل التصنيف'),
      content: SizedBox(
        width: 430,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_saving) const LinearProgressIndicator(),
                if (_message != null)
                  Semantics(liveRegion: true, child: Text(_message!)),
                TextFormField(
                  key: const ValueKey('category-name'),
                  controller: _name,
                  enabled: !_saving && !_review,
                  maxLength: 160,
                  decoration: const InputDecoration(labelText: 'اسم التصنيف'),
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ? 'اسم التصنيف مطلوب' : null,
                ),
                TextFormField(
                  key: const ValueKey('category-parent'),
                  controller: _parent,
                  enabled: !_saving && !_review,
                  decoration: const InputDecoration(
                    labelText: 'معرّف التصنيف الأب — اختياري',
                    helperText: 'أصل مثبت من الشركة نفسها فقط، دون دورات أو إعادة ربط سجلات مبهمة.',
                    helperMaxLines: 3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _close,
          child: Text(_review ? 'العودة للمراجعة' : 'إلغاء'),
        ),
        FilledButton(
          onPressed: _saving || _review ? null : _save,
          child: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ'),
        ),
      ],
    ),
  );
}
