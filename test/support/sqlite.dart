import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Points sqflite at FFI and a temp databases directory for this test file.
/// Returns a function that hands out a fresh database file name per call.
String Function() useTempSqlite() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('budget_db_test');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  tearDownAll(() => dir.delete(recursive: true));
  var count = 0;
  return () => 'test_${count++}.db';
}
