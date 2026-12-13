import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  bool _changedByUser = false;

  @override
  ThemeMode build() {
    unawaited(_restore());
    return ThemeMode.light;
  }

  Future<void> _restore() async {
    try {
      final database = await ref.read(localDatabaseProvider.future);
      final stored = database.appSetting('theme_mode');
      final parsed = ThemeMode.values.where((mode) => mode.name == stored);
      if (!_changedByUser && parsed.isNotEmpty) state = parsed.first;
    } catch (_) {
      // Keep the readable light default if local preference storage is absent.
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    _changedByUser = true;
    state = mode;
    try {
      final database = await ref.read(localDatabaseProvider.future);
      database.setAppSetting('theme_mode', mode.name);
    } catch (_) {
      // The setting remains effective for the current application session.
    }
  }
}
