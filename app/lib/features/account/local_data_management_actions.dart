part of 'local_data_management_screen.dart';

extension _ManagementActions on _LocalDataManagementScreenState {
  SessionUser _requireOwner(LocalDatabase db) {
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final saved = LocalEntityStore(db).get('session_user', user.id);
      if (saved == null) throw StateError('لم تعد هوية المالك صالحة');
      user = SessionUser.fromJson(saved);
    }
    if (user == null ||
        !user.isActive ||
        !user.isWorkspaceOwner ||
        user.mustChangePassword) {
      throw StateError('هذه العملية تشمل مساحة الجهاز كلها وتتطلب مالكها');
    }
    return user;
  }

  Future<T?> _maintenance<T>(
    LocalDatabase db,
    Future<T> Function() work,
  ) async {
    if (_busy) return null;
    Object? lease;
    final actor = ref.read(sessionProvider).asData?.value;
    bool current() =>
        mounted &&
        !db.isClosed &&
        identical(db, ref.read(localDatabaseProvider).asData?.value) &&
        identical(actor, ref.read(sessionProvider).asData?.value);
    _setBusy(true);
    try {
      if (!current()) throw StateError('maintenance_context_changed');
      _requireOwner(db);
      lease = db.beginMaintenance();
      ref.read(maintenanceNetworkGateProvider).cancelTransfersForMaintenance();
      await Future.wait([
        if (ref.exists(nativeHostProcessProvider))
          ref.read(nativeHostProcessProvider).stop(),
        ref.read(syncRuntimeProvider).waitUntilIdle(),
        ref.read(maintenanceNetworkGateProvider).waitUntilAuthIdle(),
        ref.read(maintenanceNetworkGateProvider).waitUntilTransfersIdle(),
      ]).timeout(const Duration(seconds: 45));
      if (!current()) throw StateError('maintenance_context_changed');
      _requireOwner(db);
      return await db.runMaintenanceWork(lease, () async {
        final result = await work();
        if (!current()) throw StateError('maintenance_context_changed');
        return result;
      });
    } catch (_) {
      if (mounted) {
        _message(
          'تعذر إكمال العملية. راجع حالة البيانات والملف؛ المزامنة تبقى معلقة إذا تم اعتماد الاستعادة.',
        );
      }
      return null;
    } finally {
      if (lease != null) db.endMaintenance(lease);
      if (mounted && ref.exists(nativeHostProvider)) {
        ref.invalidate(nativeHostProvider);
      }
      _setBusy(false);
    }
  }

  Future<void> _exportBackup(LocalDatabase db) async {
    await _maintenance(db, () async {
      final actor = _requireOwner(db);
      final device = db.deviceId();
      final vault = _backupSecrets();
      final portable = await askExportPassphrase(context);
      if (portable == null || !mounted) return;
      final password = portable.isEmpty
          ? LocalBackupSecrets.generate()
          : portable;
      final revision = db.businessRevision;
      final sqlite = db.createSqliteBusinessSnapshot();
      final bundleBytes = await SqliteBackupBundle.encode(
        db,
        sqlite,
        deviceId: db.deviceId(),
      );
      final bundle = await SqliteBackupBundle.decode(bundleBytes);
      await bundle.verifyMedia(db);
      final bytes = await _backup.encryptBytes(bundleBytes, password);
      void current() {
        if (!mounted ||
            _requireOwner(db).id != actor.id ||
            db.deviceId() != device) {
          throw StateError('backup_owner_changed');
        }
      }

      await vault.remember(
        actor.id,
        device,
        bytes,
        password,
        assertCurrent: current,
      );

      final name =
          'workspace-${DateTime.now().toUtc().millisecondsSinceEpoch}.alabersqlite';
      if (!mounted || revision != db.businessRevision) {
        throw StateError('تغيرت البيانات أثناء إعداد النسخة');
      }
      _requireOwner(db);
      final saved = await _saveSnapshotFile(bytes, name);
      if (!saved || !mounted) return;
      // A browser download/share callback alone does not prove durable storage.
      if (bundle.mediaComplete &&
          revision == db.businessRevision &&
          await _verifySavedSnapshot(db, password, revision, bundle)) {
        _lastBackupRevision = revision;
        _lastBackupDigest =
            (bundle.manifest['database'] as Map)['sha256'] as String;
      } else {
        _lastBackupRevision = null;
        _lastBackupDigest = null;
      }
      _message(
        bundle.mediaComplete ? 'النسخة مشفّرة. استعادتها على هذا الجهاز فقط.' : 'النسخة تحتوي روابط صور خارجية غير محفوظة؛ لا تعد نسخة صور مكتملة ولن تسمح بالتصفير.',
      );
    });
  }

  Future<bool> _verifySavedSnapshot(
    LocalDatabase db,
    String password,
    int revision,
    SqliteBackupBundle expected,
  ) async {
    _lastBackupRevision = null;
    _lastBackupDigest = null;
    if (!mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('التحقق من الملف المحفوظ'),
        content: const Text(
          'أعد اختيار ملف النسخة الذي حفظته خارج التطبيق. لا يُتاح التصفير بمجرد بدء تنزيل أو مشاركة الملف.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لاحقاً'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('اختيار الملف والتحقق'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return false;
    final saved = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Encrypted SQLite bundle',
          extensions: ['alabersqlite'],
        ),
      ],
    );
    if (saved == null ||
        !mounted ||
        await saved.length() > LocalDataBackupService.maxArchiveBytes) {
      return false;
    }
    final clear = await _backup.decryptBytes(
      await saved.readAsBytes(),
      password,
    );
    final checked = await SqliteBackupBundle.decode(clear);
    await checked.verifyMedia(db);
    _requireOwner(db);
    return mounted &&
        revision == db.businessRevision &&
        checked.mediaComplete &&
        (checked.manifest['database'] as Map)['sha256'] ==
            (expected.manifest['database'] as Map)['sha256'];
  }

  Future<bool> _saveSnapshotFile(
    List<int> bytes,
    String name, {
    String extension = 'alabersqlite',
  }) async {
    final file = XFile.fromData(
      Uint8List.fromList(bytes),
      name: name,
      mimeType: 'application/octet-stream',
    );
    if (kIsWeb) {
      await file.saveTo(name);
      return true;
    }
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final result = await share.SharePlus.instance.share(
        share.ShareParams(
          files: [file],
          fileNameOverrides: [name],
          subject: name,
        ),
      );
      return result.status == share.ShareResultStatus.success;
    }
    final location = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [
        XTypeGroup(label: 'Encrypted backup', extensions: [extension]),
      ],
    );
    if (location == null) return false;
    await file.saveTo(location.path);
    return true;
  }

  Future<void> _restoreBackup(LocalDatabase db) async {
    final completed = await _maintenance<bool>(db, () async {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Encrypted workspace backup',
            extensions: ['alabersqlite', 'alaber'],
          ),
        ],
      );
      if (file == null || !mounted) return false;
      if (await file.length() > LocalDataBackupService.maxArchiveBytes) {
        throw const FormatException('ملف كبير');
      }
      final actor = _requireOwner(db);
      final device = db.deviceId();
      // A fresh workspace persists its device ID on first access. Capture
      // the review revision after that expected write, not before it.
      final revision = db.businessRevision;
      final bytes = await file.readAsBytes();
      void current() {
        if (!mounted ||
            _requireOwner(db).id != actor.id ||
            db.deviceId() != device) {
          throw StateError('backup_owner_changed');
        }
      }

      final password = await _backupSecrets().recall(
        actor.id,
        device,
        bytes,
        assertCurrent: current,
      );
      var secret = password;
      if (secret == null || secret.isEmpty) {
        // The same-install key was created with the old build and lived only in
        // this device's secure storage. A portable passphrase is the only way to
        // open such an archive; it is verified before any data is replaced.
        if (!mounted) return false;
        secret = await askRestorePassphrase(context);
        if (secret == null || !mounted) {
          _message(
            'مفتاح هذه النسخة غير موجود في هذا الجهاز. لم تُستبدل البيانات.',
          );
          return false;
        }
        try {
          final probe = await _backup.decryptBytes(bytes, secret);
          if (probe.isEmpty || probe.length < 4) throw const FormatException();
        } catch (_) {
          _message('كلمة المرور لا تفتح هذه النسخة. لم تُستبدل البيانات.');
          return false;
        }
        await _backupSecrets().remember(
          actor.id,
          device,
          bytes,
          secret,
          assertCurrent: current,
        );
      }
      final clear = await _backup.decryptBytes(bytes, secret);
      if (clear.length < 4 || clear[0] != 0x50 || clear[1] != 0x4b) {
        _message(
          'هذا تصدير الصفوف القديم، وليس حزمة SQLite. لم تُستبدل البيانات. احتفظ به لمسار التحويل المعتمد.',
        );
        return false;
      }
      final bundle = await SqliteBackupBundle.decode(clear);
      final counts = db.inspectSqliteBusinessSnapshot(bundle.sqlite);
      await bundle.verifyMedia(db);
      final source = bundle.manifest['sourceDeviceHash'];
      final sameDevice =
          source == await backupDigest(utf8.encode(db.deviceId()));
      if (!sameDevice &&
          ((counts['sync_operations'] ?? 0) > 0 ||
              (counts['sync_conflicts'] ?? 0) > 0)) {
        _message(
          'النسخة مرتبطة بمزامنة جهاز آخر. يلزم حل ذلك قبل الاستعادة؛ لم تُستبدل البيانات.',
        );
        return false;
      }
      if (!bundle.mediaComplete) {
        _message(
          'النسخة تتضمن صوراً خارجية غير محفوظة. الاستعادة الكاملة للصور غير متاحة لهذه الحزمة.',
        );
        return false;
      }
      final accepted = await _confirmRestore(counts);
      if (accepted != true || !mounted) return false;
      _requireOwner(db);
      if (revision != db.businessRevision) {
        throw StateError('تغيرت البيانات أثناء مراجعة النسخة');
      }
      db.restoreSqliteBusinessSnapshot(bundle.sqlite);
      await flushLocalDatabase();
      _lastBackupRevision = null;
      _lastBackupDigest = null;
      if (!db.requiresRestoreReview ||
          !identical(db, ref.read(localDatabaseProvider).asData?.value)) {
        throw StateError('restore_commit_or_quarantine_not_verified');
      }
      return true;
    });
    if (completed != true || !mounted) return;
    // The maintenance lease is ended before acknowledgement/reopening. No
    // timers, snackbars or provider invalidation can hide this confirmation.
    _setBusy(true);
    try {
      await showVerifiedImportCompletion(context);
      if (!mounted) return;
      _refreshAfterMaintenance();
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _confirmAndReset(LocalDatabase db) async {
    var reopen = false;
    await _maintenance(db, () async {
      if (_lastBackupRevision != db.businessRevision ||
          _lastBackupDigest == null) {
        _message(
          'أنشئ واحفظ نسخة SQLite مكتملة الآن. تغيّر البيانات أو مغادرة الشاشة يتطلب نسخة جديدة.',
        );
        return;
      }
      final revision = db.businessRevision;
      final accepted = await _typedConfirmation(
        title: 'تصفير جميع بيانات الأعمال المحلية',
        description: 'هذا ليس حذفاً انتقائياً للتجربة. سيحذف الطلبات والقيود والمنتجات المحلية كلها. تابع فقط بعد التأكد أن ملف النسخة محفوظ خارج التطبيق وأن مساحة العمل تجريبية بالكامل.',
        word: 'RESET',
        action: 'تصفير مساحة العمل بعد النسخ',
      );
      if (accepted != true || !mounted) return;
      _requireOwner(db);
      if (revision != db.businessRevision || revision != _lastBackupRevision) {
        throw StateError('تغيرت البيانات؛ أنشئ نسخة جديدة');
      }
      db.resetLocalBusinessData(suspendSync: true);
      await seedLocalReviewDatabase(db, ref.read(localAuthServiceProvider));
      await flushLocalDatabase();
      _lastBackupRevision = null;
      _lastBackupDigest = null;
      reopen = true;
      if (mounted) {
        _message(
          'تم تصفير مساحة العمل بإقرار المالك دون معاملات تجريبية. المزامنة الخارجية معلقة للمراجعة.',
        );
      }
    });
    if (reopen && mounted) _refreshAfterMaintenance();
  }

  void _refreshAfterMaintenance() {
    // Re-read business projections without disposing a live database connection.
    ref.invalidate(selectedCompanyProvider);
    ref.invalidate(selectedWarehouseProvider);
    ref.invalidate(sessionProvider);
  }

  Future<void> _reviewLegacyFootprint(LocalDatabase db) async {
    await _maintenance(db, () async {
      final report = db.inspectLegacyExperimentFootprint();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('مراجعة آثار تجربة سابقة'),
          content: SingleChildScrollView(
            child: Text(
              'المراجعة لا تحذف شيئاً ولا تستنتج أن بيانات شركة كاملة تجريبية.\n'
              'سجلات تحمل وسم مصدر صريح: ${report['explicitRows']}\n'
              'مراجع مشتبه بها تحتاج مراجعة: ${report['referenceHints']}\n'
              'فواتير أو قيود مالية محتملة: ${report['financialRows']}\n'
              'عند اختلاط التجربة ببيانات حقيقية، لا تستخدم التصفير. يلزم مسار محاسبي انتقائي معتمد.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      );
    });
  }
}
