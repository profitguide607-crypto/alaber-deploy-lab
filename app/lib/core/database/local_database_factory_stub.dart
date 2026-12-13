import 'package:sqlite3/common.dart';

Future<CommonDatabase> openLocalDatabase() => Future.error(
  UnsupportedError('Persistent SQLite is unavailable on this platform'),
);

CommonSqlite3 localDatabaseSqliteEngine() =>
    throw UnsupportedError('SQLite unavailable');
Future<void> flushLocalDatabase() =>
    Future.error(UnsupportedError('SQLite unavailable'));

void closeLocalDatabase(CommonDatabase database) => database.close();
