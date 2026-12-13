import 'package:sqlite3/common.dart';

import 'local_entity_registry.dart';

void initializeLocalEntityRegistry(CommonDatabase database) {
  database.execute('''
    CREATE TABLE IF NOT EXISTS local_entity_registry (
      entity_type TEXT PRIMARY KEY,
      can_read INTEGER NOT NULL,
      can_create INTEGER NOT NULL,
      can_update INTEGER NOT NULL,
      can_delete INTEGER NOT NULL,
      sync_enabled INTEGER NOT NULL,
      notes TEXT NOT NULL DEFAULT ''
    )
  ''');
  for (final entity in localEntityRegistry) {
    database.execute(
      '''INSERT INTO local_entity_registry(entity_type,can_read,can_create,can_update,can_delete,sync_enabled,notes)
         VALUES(?,?,?,?,?,?,?) ON CONFLICT(entity_type) DO UPDATE SET
         can_read=excluded.can_read,can_create=excluded.can_create,can_update=excluded.can_update,
         can_delete=excluded.can_delete,sync_enabled=excluded.sync_enabled,notes=excluded.notes''',
      [entity.type, entity.read ? 1 : 0, entity.create ? 1 : 0,
        entity.update ? 1 : 0, entity.delete ? 1 : 0, entity.sync ? 1 : 0, entity.notes],
    );
  }
}
