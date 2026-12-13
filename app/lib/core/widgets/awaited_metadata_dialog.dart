import 'package:flutter/material.dart';

import '../routing/unsaved_changes_guard.dart';

/// Only explicit metadata drafts. Never use for payments, approval or posting.
/// Completion requires the supplied repository acknowledgement; no retry after
/// an uncertain failure and no implicit offline enqueue or success timer.
class AwaitedMetadataDialog extends StatefulWidget {
  const AwaitedMetadataDialog({
    super.key,
    required this.title,
    required this.content,
    required this.formKey,
    required this.prepare,
    required this.onSave,
    required this.isCurrent,
    required this.saveLabel,
    this.onFailure,
  });
  final String title, saveLabel;
  final Widget content;
  final GlobalKey<FormState> formKey;
  final Map<String, dynamic> Function() prepare;
  final Future<void> Function(Map<String, dynamic>) onSave;
  final bool Function() isCurrent;
  final VoidCallback? onFailure;
  @override
  State<AwaitedMetadataDialog> createState() => _AwaitedMetadataDialogState();
}

class _AwaitedMetadataDialogState extends State<AwaitedMetadataDialog> {
  final _guard = UnsavedChangesController();
  bool _busy = false, _review = false, _closing = false;
  String? _error;
  bool _current() {
    try {
      return mounted && widget.isCurrent();
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _guard.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_busy || _closing) return;
    _closing = true;
    try {
      if (await _guard.confirmIfNeeded(context) && mounted && !_busy) {
        Navigator.of(context).pop(false);
      }
    } finally {
      _closing = false;
    }
  }

  Future<void> _save() async {
    if (_busy ||
        _review ||
        _closing ||
        widget.formKey.currentState?.validate() != true) {
      return;
    }
    if (!_current()) {
      setState(() {
        _review = true;
        _error = 'تغير السياق؛ أعد فتح الشاشة من الجلسة والشركة الحاليتين.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = widget.prepare();
      await widget.onSave(data);
      if (!mounted) return;
      if (!_current()) throw StateError('metadata_context_changed');
      _guard.markClean();
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      widget.onFailure?.call();
      setState(() {
        _busy = false;
        _review = true;
        _error = 'لم يُتحقق من اكتمال الحفظ. بقيت المدخلات هنا؛ راجع السجل الأصلي قبل إعادة الإرسال لتجنب التكرار. لم يُنشأ بديل محلي تلقائيًا.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_busy && !_guard.isDirty,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !_busy) {
        _cancel();
      }
    },
    child: AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(liveRegion: true, child: Text(_error!)),
                ),
              AbsorbPointer(
                absorbing: _busy || _review,
                child: Form(
                  key: widget.formKey,
                  onChanged: _guard.markDirty,
                  child: widget.content,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : _cancel,
          child: Text(_review ? 'العودة للمراجعة' : 'إلغاء'),
        ),
        FilledButton(
          onPressed: _busy || _review ? null : _save,
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          child: Text(_busy ? 'جارٍ الحفظ…' : widget.saveLabel),
        ),
      ],
    ),
  );
}

/// Controllers live until the dialog route is actually unmounted, not merely
/// until Navigator.pop completes its result (the exit transition still reads).
class MetadataControllerScope extends StatefulWidget {
  const MetadataControllerScope({
    super.key,
    required this.controllers,
    required this.child,
  });
  final List<TextEditingController> controllers;
  final Widget child;
  @override
  State<MetadataControllerScope> createState() =>
      _MetadataControllerScopeState();
}

class _MetadataControllerScopeState extends State<MetadataControllerScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
