part of 'network_settings_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
class _NetworkSaveGuard extends UnsavedChangesController {
  bool saving = false;
  @override
  Future<bool> confirmIfNeeded(BuildContext context) =>
      saving ? Future.value(false) : super.confirmIfNeeded(context);
}

extension _NetworkEditorActions on _NetworkSettingsState {
  String _snapshot(NetworkSettings s) => jsonEncode([
    s.mode.name,
    s.syncEnabled,
    s.deviceRole.name,
    s.preferredLink.name,
    s.managedByMainServer,
    s.apiBaseUrl,
    s.localCoordinatorUrl,
    s.cloudApiBaseUrl,
    s.programId,
    s.deviceId,
  ]);

  void _changed() {
    if (!mounted) return;
    _guard.saving = _feedback.busy;
    if (_feedback.dirty) {
      _guard.markDirty();
    } else {
      _guard.markClean();
    }
    setState(() {});
  }

  void _edit(NetworkSettings next) {
    if (_feedback.busy) return;
    _draft = next;
    _error = null;
    _feedback.edit(_snapshot(next));
  }

  Future<void> _save() async {
    if (_draft == null || !_feedback.canSave) return;
    final actor = ref.read(sessionProvider).asData?.value;
    if (!PermissionPolicy.screen(actor, '/account/network-settings')) return;
    final controller = ref.read(networkSettingsProvider.notifier);
    final company = ref.read(selectedCompanyProvider);
    bool current() =>
        mounted &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        PermissionPolicy.screen(
          ref.read(sessionProvider).asData?.value,
          '/account/network-settings',
        ) &&
        company == ref.read(selectedCompanyProvider) &&
        identical(controller, ref.read(networkSettingsProvider.notifier));
    if (!identical(_baseline, ref.read(networkSettingsProvider))) {
      setState(
        () => _error = 'تغيرت الإعدادات من مسار آخر؛ راجع القيم المحفوظة قبل إعادة فتح المحرر.',
      );
      return;
    }
    if (!_feedback.begin()) return;
    try {
      // R169: تجربة المالك الفعلية أظهرت أن الحفظ كان يُرفض صامتة بسبب
      // عناوين بلا مخطط (مثل 192.168.1.10:3000/v1). نُوحّد المخطط تلقائياً
      // بدل رفض الحفظ، مع بقاء التحقق الصارم على الشكل النهائي.
      final fixed = _draft!.copyWith(
        apiBaseUrl: _ensureScheme(_draft!.apiBaseUrl),
        localCoordinatorUrl: _ensureScheme(_draft!.localCoordinatorUrl),
        cloudApiBaseUrl: _ensureScheme(_draft!.cloudApiBaseUrl),
      );
      _draft = fixed;
      await controller.update(fixed, isCurrent: current);
      if (!mounted) return;
      if (!identical(actor, ref.read(sessionProvider).asData?.value) ||
          !identical(controller, ref.read(networkSettingsProvider.notifier))) {
        _feedback.fail();
        setState(
          () => _error = 'تغير السياق بعد بدء الحفظ؛ أعد فتح الإعدادات وراجع القيم الفعلية.',
        );
        return;
      }
      _baseline = _draft = ref.read(networkSettingsProvider);
      _revision++;
      _feedback.succeed(persistedSnapshot: _snapshot(_draft!));
      showAutoSnack(context, 'تم حفظ الإعدادات محليًا؛ لا يعني ذلك نجاح اتصال أو مزامنة أو قبول خادم.',);
    } catch (_) {
      _feedback.fail();
      if (mounted) {
        setState(
          () => _error = 'تعذر اعتماد الإعدادات؛ لم تُعرض كإعدادات مطبقة. راجع العناوين والتخزين والسياق.',
        );
      }
    }
  }

  String _ensureScheme(String url) {
    final v = url.trim();
    if (v.isEmpty || v.startsWith('http://') || v.startsWith('https://')) {
      return v;
    }
    return 'https://$v';
  }

  String _sourceLabel(String source, bool arabic) {
    switch (source) {
      case 'localCoordinatorUrl':
        return arabic ? 'عنوان الجهاز الرئيسي المحلي' : 'local main server URL';
      case 'cloudApiBaseUrl':
        return arabic ? 'عنوان API السحابي' : 'cloud API URL';
      default:
        return arabic ? 'عنوان API الاحتياطي' : 'fallback API URL';
    }
  }
}
