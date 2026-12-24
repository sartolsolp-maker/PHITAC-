import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

part 'database.g.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

@DriftDatabase(include: {'schema.drift'})
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'phitac'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seed();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(inventoryMovements);
            await m.createTable(salesInvoiceItems);
          }
        },
        beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
      );

  Future<void> _seed() async {
    await customStatement("INSERT INTO currencies VALUES ('SYP','الليرة السورية'),('USD','الدولار الأمريكي')");
    for (final role in ['مدير النظام', 'الكاشير', 'المحاسب', 'موظف المستودع']) {
      await customStatement('INSERT INTO roles (id, name) VALUES (?, ?)', [const Uuid().v4(), role]);
    }
    await customStatement('INSERT INTO warehouses (id, name) VALUES (?, ?)', [const Uuid().v4(), 'المستودع الرئيسي']);
  }
}
