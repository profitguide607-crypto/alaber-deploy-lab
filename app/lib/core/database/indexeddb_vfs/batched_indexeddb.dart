// Derived from sqlite3 3.8.0 (Simon Binder), MIT; see LICENSE and provenance.json.
// Only initial block reads are paged; persistence schema/write code is retained.
@JS()
library;

// Pinned upstream internals are intentional; reviewed via provenance.json.
// ignore_for_file: implementation_imports
import 'dart:async';
import 'dart:collection';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:sqlite3/src/wasm/async.dart';
import 'package:sqlite3/src/constants.dart';
import 'package:sqlite3/src/vfs.dart';
import 'package:sqlite3/src/wasm/js_interop.dart';
import 'package:sqlite3/src/in_memory_vfs.dart';
import 'package:sqlite3/src/utils.dart';
import 'package:typed_data/typed_buffers.dart';
import 'package:web/web.dart' as web;
part 'indexeddb_storage.dart';
part 'indexeddb_files.dart';
part 'indexeddb_work.dart';
