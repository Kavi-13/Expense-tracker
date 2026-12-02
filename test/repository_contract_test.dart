import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/sqflite_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/repository_contract.dart';
import 'support/sqlite.dart';

void main() {
  final freshDb = useTempSqlite();
  group('MemoryRepository', () => repositoryContract(() async => MemoryRepository()));
  group('SqfliteRepository', () => repositoryContract(() => SqfliteRepository.open(name: freshDb())));
}
