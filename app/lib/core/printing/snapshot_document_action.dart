import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_providers.dart';
import '../database/local_database.dart';
import 'document_snapshot.dart';
import 'guarded_document_preview.dart';
import 'package:app/core/widgets/status_snack.dart';
export 'document_snapshot.dart';

/// Reuses the existing preview, not a second screen or a new financial record.
class SnapshotDocumentAction extends ConsumerStatefulWidget {
  const SnapshotDocumentAction({
    super.key,
    required this.companyId,
    required this.documentId,
    required this.canRead,
    required this.snapshot,
    this.scopeKey = '',
    this.label = 'معاينة المستند',
  });
  final String companyId, documentId, scopeKey, label;
  final bool Function(WidgetRef) canRead;
  final DocumentSnapshot Function(WidgetRef) snapshot;
  @override
  ConsumerState<SnapshotDocumentAction> createState() => _SnapshotActionState();
}

class _SnapshotActionState extends ConsumerState<SnapshotDocumentAction> {
  bool _busy = false;
  bool _allowed() {
    try {
      final actor = ref.read(sessionProvider).asData?.value;
      final db = ref.read(localDatabaseProvider).asData?.value;
      return mounted &&
          actor != null &&
          actor.id.isNotEmpty &&
          widget.companyId.isNotEmpty &&
          widget.documentId.isNotEmpty &&
          actor.isActive &&
          !actor.isGuest &&
          !actor.mustChangePassword &&
          db != null &&
          !db.isClosed &&
          !db.isMaintenanceActive &&
          widget.canRead(ref);
    } catch (_) {
      return false;
    }
  }

  Future<void> _open() async {
    if (_busy || !_allowed()) return;
    final company = widget.companyId,
        id = widget.documentId,
        scope = widget.scopeKey;
    final pinned = pinDocumentRead(ref, () => mounted);
    bool current() =>
        pinned() &&
        _allowed() &&
        company == widget.companyId &&
        id == widget.documentId &&
        scope == widget.scopeKey;
    setState(() => _busy = true);
    try {
      if (!current()) return;
      final doc = widget.snapshot(ref);
      final bytes = await doc.toPdf();
      if (!mounted || !current()) return;
      await showGuardedDocumentPreview(
        context,
        bytes: bytes,
        title: doc.title,
        fileName: 'document-$id.pdf',
        pageFormat: doc.pageFormat,
        isCurrent: current,
      );
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذرت معاينة المستند. تحقق من الصلاحيات والبيانات المحفوظة ثم أعد المحاولة.',);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    ref.watch(localDatabaseProvider);
    if (!_allowed()) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: ValueKey('snapshot-${widget.documentId}'),
      onPressed: _busy ? null : _open,
      icon: const Icon(Icons.description_outlined),
      label: Text(_busy ? 'جارٍ التجهيز…' : widget.label),
    );
  }
}
