import 'package:sqlite3/common.dart';

import 'local_database_factory_stub.dart'
    if (dart.library.io) 'local_database_factory_native.dart'
    if (dart.library.js_interop) 'local_database_factory_web.dart'
    as platform;

Future<CommonDatabase> openLocalDatabase() => platform.openLocalDatabase();
CommonSqlite3 localDatabaseSqliteEngine() =>
    platform.localDatabaseSqliteEngine();
Future<void> flushLocalDatabase() => platform.flushLocalDatabase();
void closeLocalDatabase(CommonDatabase database) =>
    platform.closeLocalDatabase(database);
