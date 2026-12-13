import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../routing/app_preferences.dart';
import '../session/session_providers.dart';
import 'local_database.dart';

/// Build-time switch for guard diagnostics. Default false keeps production
/// behaviour and messages byte-identical; enable with
/// `--dart-define=REPO_GUARD_DIAG=true` to learn WHICH check fired.
const bool kRepoGuardDiagnostic = bool.fromEnvironment(
  'REPO_GUARD_DIAG',
  defaultValue: false,
);

void _guardTrace(
  String stage,
  Object? actor,
  Object? company,
  Object? db,
  Object? curActor,
  Object? curCompany,
  Object? curDb,
) {
  if (!kRepoGuardDiagnostic) return;
  // Identity hashes only: never values, never personal data.
  // ignore: avoid_print
  print(
    '[repo-guard] stage=$stage '
    'actor=${identityHashCode(actor)} curActor=${identityHashCode(curActor)} '
    'company=${identityHashCode(company)} curCompany=${identityHashCode(curCompany)} '
    'db=${identityHashCode(db)} curDb=${identityHashCode(curDb)} '
    'actorSame=${identical(actor, curActor)} '
    'dbSame=${identical(db, curDb)} '
    'companyEq=${company == curCompany}',
  );
}

/// Capture before remote/file awaits. A provider rebuild, session change or
/// selected-company change invalidates both persistence and returned results.
Future<T> runRepositoryWork<T>(
  Ref ref,
  Future<T> Function() work, {
  bool Function()? isAllowed,
}) async {
  final actor = ref.read(sessionProvider).asData?.value;
  final company = ref.read(selectedCompanyProvider);
  final database = await ref.read(localDatabaseProvider.future);
  bool current() {
    try {
      return identical(
            ref.read(localDatabaseProvider).asData?.value,
            database,
          ) &&
          identical(ref.read(sessionProvider).asData?.value, actor) &&
          ref.read(selectedCompanyProvider) == company &&
          (isAllowed?.call() ?? true);
    } catch (_) {
      return false;
    }
  }

  Object? readOrNull(Object? Function() f) {
    try {
      return f();
    } catch (_) {
      return null;
    }
  }

  final curCompanyPre = readOrNull(() => ref.read(selectedCompanyProvider));
  final curActorPre = readOrNull(() => ref.read(sessionProvider).asData?.value);
  final curDbPre = readOrNull(() => ref.read(localDatabaseProvider).asData?.value);
  if (!current()) {
    _guardTrace('pre', actor, company, database, curActorPre, curCompanyPre, curDbPre);
    // ALLOWED_TRACE
    if (kRepoGuardDiagnostic) {
      // ignore: avoid_print
      print('[repo-guard] isAllowed=${isAllowed == null ? "no-callback" : isAllowed()}');
    }
    throw LocalWriteBlocked(
      kRepoGuardDiagnostic
          ? 'repository_context_changed:pre'
          : 'repository_context_changed',
    );
  }
  final result = await database.guardDeferredWrites(work, isCurrent: current);
  if (!current() || database.isClosed) {
    final curCompanyPost = readOrNull(() => ref.read(selectedCompanyProvider));
    final curActorPost = readOrNull(() => ref.read(sessionProvider).asData?.value);
    final curDbPost = readOrNull(() => ref.read(localDatabaseProvider).asData?.value);
    _guardTrace('post', actor, company, database, curActorPost, curCompanyPost, curDbPost);
    if (kRepoGuardDiagnostic) {
      // ignore: avoid_print
      print('[repo-guard] database.isClosed=${database.isClosed}');
    }
    throw LocalWriteBlocked(
      kRepoGuardDiagnostic
          ? 'repository_context_changed:post'
          : 'repository_context_changed',
    );
  }
  return result;
}
