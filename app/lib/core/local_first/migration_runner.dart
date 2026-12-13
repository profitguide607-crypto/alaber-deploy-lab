import 'package:sqlite3/common.dart';

import 'canonical_json.dart';
import 'lf_schema.dart';

/// Thrown when a migration that already ran has been edited.
///
/// Silently re-running an edited migration is how schemas diverge between a
/// device that upgraded and one that installed fresh. Failing loudly is the only
/// safe option.
class LfSchemaMismatch implements Exception {
  const LfSchemaMismatch({
    required this.version,
    required this.stored,
    required this.actual,
  });

  final int version;
  final String stored;
  final String actual;

  @override
  String toString() =>
      'LfSchemaMismatch: migration v$version was edited after it applied '
      '(stored $stored, actual $actual). Add a new migration instead.';
}

class LfMigration {
  const LfMigration({
    required this.version,
    required this.name,
    required this.statements,
  });

  final int version;
  final String name;
  final List<String> statements;

  String get checksum => statementsChecksum(statements);
}

/// Installs and upgrades the on-device schema with a checksum ledger.
class MigrationRunner {
  MigrationRunner(this._db, {List<LfMigration>? migrations})
    : _migrations = migrations ?? defaultMigrations {
    _ensureLedger();
  }

  static final List<LfMigration> defaultMigrations = <LfMigration>[
    LfMigration(
      version: 1,
      name: 'local_first_baseline',
      statements: lfSchemaV1,
    ),
  ];

  final CommonDatabase _db;
  final List<LfMigration> _migrations;

  /// Pragmas that must hold on every connection before any statement runs.
  ///
  /// `journal_mode=WAL` returns a row rather than failing on an in-memory
  /// database, so it is executed through [CommonDatabase.select] and its result
  /// is intentionally ignored.
  static void configure(CommonDatabase db) {
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA recursive_triggers = ON');
    try {
      db.select('PRAGMA journal_mode = WAL');
    } catch (_) {
      // In-memory databases do not support WAL; correctness does not depend on it.
    }
  }

  void _ensureLedger() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS lf_schema_migrations (
        version INTEGER PRIMARY KEY, name TEXT NOT NULL,
        checksum TEXT NOT NULL, applied_at_ms INTEGER NOT NULL
      )
    ''');
  }

  int get appliedVersion {
    final rows = _db.select(
      'SELECT COALESCE(MAX(version), 0) AS v FROM lf_schema_migrations',
    );
    return (rows.first['v']! as num).toInt();
  }

  List<int> get appliedVersions => _db
      .select('SELECT version FROM lf_schema_migrations ORDER BY version')
      .map((r) => (r['version']! as num).toInt())
      .toList(growable: false);

  /// Applies every pending migration in version order, each in its own
  /// transaction, and records its checksum.
  int run({DateTime? now}) {
    final ordered = _migrations.toList()
      ..sort((a, b) => a.version.compareTo(b.version));
    var applied = 0;
    for (final migration in ordered) {
      final stored = _storedChecksum(migration.version);
      if (stored != null) {
        if (stored != migration.checksum) {
          throw LfSchemaMismatch(
            version: migration.version,
            stored: stored,
            actual: migration.checksum,
          );
        }
        continue;
      }
      final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
      _db.execute('BEGIN IMMEDIATE');
      try {
        for (final statement in migration.statements) {
          _db.execute(statement);
        }
        _db.execute(
          '''INSERT INTO lf_schema_migrations(version,name,checksum,applied_at_ms)
             VALUES(?,?,?,?)''',
          [migration.version, migration.name, migration.checksum, stamp],
        );
        _db.execute('COMMIT');
      } catch (_) {
        _db.execute('ROLLBACK');
        rethrow;
      }
      applied++;
    }
    return applied;
  }

  String? _storedChecksum(int version) {
    final rows = _db.select(
      'SELECT checksum FROM lf_schema_migrations WHERE version = ?',
      [version],
    );
    return rows.isEmpty ? null : rows.first['checksum'] as String;
  }

  /// True when the ledger matches the code exactly: every migration applied and
  /// nothing extra present.
  bool get isUpToDate {
    final expected = <int>[for (final m in _migrations) m.version]..sort();
    final actual = appliedVersions;
    if (expected.length != actual.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (expected[i] != actual[i]) return false;
    }
    return appliedVersion == lfSchemaVersion;
  }
}
