import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/theme/font_licenses.dart';
import 'core/database/local_database.dart';
import 'features/account/company_archive_startup.dart';

/// Accessibility may be enabled independently; it never creates business data.
const bool kWebAccessibilitySemantics = bool.fromEnvironment(
  'WEB_ACCESSIBILITY_SEMANTICS',
  defaultValue: false,
);

/// Startup archive recovery is opt-in; the backup/restore screen in the
/// account area is the normal entry point.
const bool kStartupCompanyArchiveGate = bool.fromEnvironment(
  'STARTUP_COMPANY_ARCHIVE',
  defaultValue: false,
);

SemanticsHandle? _semanticsHandle;

class _StartupWorkspace extends ConsumerStatefulWidget {
  const _StartupWorkspace();

  @override
  ConsumerState<_StartupWorkspace> createState() => _StartupWorkspaceState();
}

class _StartupWorkspaceState extends ConsumerState<_StartupWorkspace> {
  bool _continue = false;

  @override
  Widget build(BuildContext context) {
    if (_continue) return const AlAberApp();
    return ref
        .watch(localDatabaseProvider)
        .when(
          loading: () => const MaterialApp(
            home: Scaffold(body: Center(child: CircularProgressIndicator())),
          ),
          error: (error, stack) => const AlAberApp(),
          data: (database) =>
              kStartupCompanyArchiveGate &&
              database.canImportIndependentCompanyArchive
              ? CompanyArchiveStartup(
                  database: database,
                  onContinue: () => setState(() => _continue = true),
                )
              : const AlAberApp(),
        );
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledHeadingLicense();
  if (kIsWeb || kWebAccessibilitySemantics) {
    _semanticsHandle ??= SemanticsBinding.instance.ensureSemantics();
  }
  runApp(const ProviderScope(child: _StartupWorkspace()));
}
