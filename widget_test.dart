import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phitac/core/password.dart';
import 'package:phitac/data/database.dart';
import 'package:phitac/data/services/store.dart';
import 'package:phitac/features/dashboard/queries.dart';

void main() {
  test('تجزئة كلمة المرور', () async {
    final salt = newSalt();
    expect(await hashPassword('secret123', salt), await hashPassword('secret123', salt));
    expect(await hashPassword('other1234', salt), isNot(await hashPassword('secret123', salt)));
  });

  test('إنشاء قاعدة البيانات وبياناتها الأساسية', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    expect((await db.customSelect('SELECT * FROM roles').get()).length, 4);
    expect((await db.customSelect(latestSql).get()), isEmpty);
  });

  test('البيع يخفض المخزون ويمنع تجاوزه', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.customStatement("INSERT INTO users (id, username, password_hash, salt) VALUES ('u','a','h','s')");
    final store = Store(db, 'a');
    await store.addProduct('سكر', null, 'SYP', 100, 150, 2, 0);
    final id = (await db.customSelect('SELECT id FROM products').getSingle()).read<String>('id');
    final line = CartLine(id, 'سكر', 'SYP', 150)..qty = 3;
    await expectLater(store.sellCash([line], 1000), throwsStateError);
    expect(await db.customSelect('SELECT * FROM sales_invoices').get(), isEmpty);
    line.qty = 2;
    await store.sellCash([line], 1000);
    final row = await db.customSelect('SELECT qty FROM inventory_balances').getSingle();
    expect(row.read<double>('qty'), 0);
  });
}
