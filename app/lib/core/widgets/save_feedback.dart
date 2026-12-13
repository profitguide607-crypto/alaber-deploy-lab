import 'dart:async';

import 'package:flutter/material.dart';

enum SavePhase { clean, dirty, saving, saved, failed }

/// Presentation state only. Success must be reported by the write repository,
/// never inferred from a tap, a timer, or completion of validation.
class SaveFeedbackController extends ChangeNotifier {
  SaveFeedbackController({this.successDuration = const Duration(seconds: 2)});

  final Duration successDuration;
  SavePhase _phase = SavePhase.clean;
  String _baseline = '';
  String _current = '';
  String _submitted = '';
  bool _newRecord = false;
  Timer? _timer;
  bool _disposed = false;

  SavePhase get phase => _phase;
  bool get busy => _phase == SavePhase.saving;
  bool get dirty => _newRecord || _current != _baseline;
  bool get canSave => dirty && !busy;

  void load(String snapshot, {bool newRecord = false, bool notify = true}) {
    if (busy) return;
    _timer?.cancel();
    _baseline = _current = snapshot;
    _newRecord = newRecord;
    final next = newRecord ? SavePhase.dirty : SavePhase.clean;
    if (notify) {
      _set(next);
    } else {
      _phase = next;
    }
  }

  void edit(String snapshot) {
    final saving = busy;
    _timer?.cancel();
    _current = snapshot;
    _set(
      saving ? SavePhase.saving : (dirty ? SavePhase.dirty : SavePhase.clean),
    );
  }

  bool begin() {
    if (!canSave) return false;
    _timer?.cancel();
    _submitted = _current;
    _set(SavePhase.saving);
    return true;
  }

  void succeed({String? persistedSnapshot}) {
    if (_disposed || !busy) return;
    _baseline = persistedSnapshot ?? _submitted;
    // An explicit snapshot is only for controls reloaded from this saved row.
    if (persistedSnapshot != null) _current = persistedSnapshot;
    _newRecord = false;
    if (dirty) {
      _set(SavePhase.dirty);
      return;
    }
    _set(SavePhase.saved);
    _timer = Timer(successDuration, () {
      if (!_disposed && _phase == SavePhase.saved) _set(SavePhase.clean);
    });
  }

  void fail() {
    if (!_disposed && busy) _set(SavePhase.failed);
  }

  void _set(SavePhase value) {
    if (_disposed) return;
    _phase = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// Reusable for persistent editors; one-shot dialogs retain save-and-close.
/// Text and icons accompany colors so the status is not color-dependent.
class SaveFeedbackButton extends StatelessWidget {
  const SaveFeedbackButton({
    super.key,
    required this.controller,
    required this.onSave,
    this.label,
    this.enabled = true,
  });

  final SaveFeedbackController controller;
  final VoidCallback onSave;
  final String? label;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final ar = Localizations.localeOf(context).languageCode == 'ar';
      final phase = controller.phase;
      final saved = phase == SavePhase.saved;
      final dirty = phase == SavePhase.dirty || phase == SavePhase.failed;
      final background = saved
          ? Colors.green.shade800
          : dirty
          ? Colors.red.shade700
          : Colors.white;
      final foreground = saved || dirty ? Colors.white : Colors.black87;
      final text = switch (phase) {
        SavePhase.saving => ar ? 'جارٍ الحفظ…' : 'Saving…',
        SavePhase.saved => ar ? 'تم الحفظ' : 'Saved',
        SavePhase.failed => ar ? 'إعادة محاولة الحفظ' : 'Retry save',
        _ => label ?? (ar ? 'حفظ' : 'Save'),
      };
      return Semantics(
        liveRegion: true,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
            disabledBackgroundColor: background,
            disabledForegroundColor: foreground,
            side: BorderSide(color: saved || dirty ? background : Colors.grey),
          ),
          onPressed: enabled && controller.canSave ? onSave : null,
          icon: controller.busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(saved ? Icons.check_circle_outline : Icons.save_outlined),
          label: Text(text),
        ),
      );
    },
  );
}
