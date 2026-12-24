import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../database.dart';

String _id() => const Uuid().v4();

class CartLine {
  CartLine(this.productId, this.name, this.currency, this.price);
  final String productId, name, currency;
  final int price;
  double qty = 1;
  int get total => (price * qty).round();
}

class Store {
  Store(this.db, this.user);
  final AppDatabase db;
  final String user;

  Future<String> _userId() async => (await db.customSelect('SELECT id FROM users WHERE username = ?', variables: [Variable.withString(user)]).getSingle()).read<String>('id');

  Future<double> _qty(String productId) async => (await db.customSelect('SELECT COALESCE(SUM(qty),0) AS q FROM inventory_balances WHERE product_id = ?', variables: [Variable.withString(productId)]).getSingle()).read<double>('q');

  // يجب استدعاؤها داخل معاملة
  Future<void> _move(String productId, double delta, String type, String uid, String note) async {
    final balance = await _qty(productId) + delta;
    if (balance < 0) throw StateError('الكمية المتوفرة لا تكفي');
    await db.customStatement('INSERT INTO inventory_balances (id, product_id, warehouse_id, qty) SELECT ?, ?, id, ? FROM warehouses WHERE 1=1 LIMIT 1 ON CONFLICT (product_id, warehouse_id) DO UPDATE SET qty = excluded.qty', [_id(), productId, balance]);
    await db.customStatement('INSERT INTO inventory_movements (id, created_by, product_id, type, qty_in, qty_out, balance, notes) VALUES (?,?,?,?,?,?,?,?)', [_id(), uid, productId, type, delta > 0 ? delta : 0, delta < 0 ? -delta : 0, balance, note]);
  }

  Future<void> addProduct(String name, String? barcode, String currency, int cost, int price, double qty, double minQty) async {
    await db.transaction(() async {
      final uid = await _userId();
      final id = _id();
      await db.customStatement('INSERT INTO products (id, created_by, name, barcode, currency, cost_minor, price_minor, min_qty) VALUES (?,?,?,?,?,?,?,?)', [id, uid, name, barcode, currency, cost, price, minQty]);
      if (qty > 0) await _move(id, qty, 'رصيد افتتاحي', uid, '');
    });
    db.markTablesUpdated(db.allTables);
  }

  Future<void> adjust(String productId, double delta, String reason) async {
    await db.transaction(() async => _move(productId, delta, 'تسوية', await _userId(), reason));
    db.markTablesUpdated(db.allTables);
  }

  Future<String> sellCash(List<CartLine> cart, double rate) async {
    if (cart.isEmpty || rate <= 0 || !rate.isFinite) {
      throw StateError('أضف منتجات وأدخل سعر صرف صحيحاً');
    }
    if (cart.any((line) => !line.qty.isFinite || line.qty <= 0)) {
      throw StateError('تحقق من كميات المنتجات');
    }
    if (cart.any((line) => line.currency != cart.first.currency)) {
      throw StateError('لا يمكن جمع عملتين في فاتورة واحدة');
    }
    final currency = cart.first.currency;
    final number = await db.transaction(() async {
      final uid = await _userId();
      final id = _id();
      final count = (await db.customSelect('SELECT COUNT(*) AS n FROM sales_invoices').getSingle()).read<int>('n');
      final number = 'S-${(count + 1).toString().padLeft(6, '0')}';
      final total = cart.fold<int>(0, (sum, l) => sum + l.total);
      await db.customStatement("INSERT INTO sales_invoices (id, created_by, number, currency, rate, status, total_minor, paid_minor) VALUES (?,?,?,?,?,'posted',?,?)", [id, uid, number, currency, rate, total, total]);
      var cost = 0;
      for (final line in cart) {
        final p = await db.customSelect('SELECT cost_minor FROM products WHERE id = ?', variables: [Variable.withString(line.productId)]).getSingle();
        final unitCost = p.read<int>('cost_minor');
        cost += (unitCost * line.qty).round();
        await db.customStatement('INSERT INTO sales_invoice_items (id, created_by, invoice_id, product_id, name, qty, price_minor, cost_minor) VALUES (?,?,?,?,?,?,?,?)', [_id(), uid, id, line.productId, line.name, line.qty, line.price, unitCost]);
        await _move(line.productId, -line.qty, 'بيع', uid, number);
      }
      await db.customStatement('UPDATE sales_invoices SET cost_minor = ? WHERE id = ?', [cost, id]);
      if (total > 0) {
        await db.customStatement("INSERT INTO cash_transactions (id, created_by, currency, direction, amount_minor, reason, document_id) VALUES (?,?,?,1,?,'بيع نقدي',?)", [_id(), uid, currency, total, id]);
      }
      return number;
    });
    db.markTablesUpdated(db.allTables);
    return number;
  }
}
