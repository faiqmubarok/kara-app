/// Angka operasional seluruh toko, tanpa rincian keuangan owner.
class CashierDailySummary {
  final DateTime date;
  final bool isToday;
  final int completed;
  final int processing;
  final int cancelled;
  final double cash;
  final double qris;
  final double openingCash;
  final double expectedCash;
  final Map<String, double> movements;
  final List<({String name, int quantity})> products;

  CashierDailySummary.fromJson(Map<String, dynamic> data)
    : date = DateTime.parse(data['business_date'] as String),
      isToday = data['is_today'] as bool,
      completed = data['completed_count'] as int,
      processing = data['processing_count'] as int,
      cancelled = data['cancelled_count'] as int,
      cash = (data['cash_sales'] as num).toDouble(),
      qris = (data['qris_sales'] as num).toDouble(),
      openingCash = (data['opening_cash'] as num).toDouble(),
      expectedCash = (data['expected_cash'] as num).toDouble(),
      movements = {
        for (final e in (data['events'] as Map<String, dynamic>? ?? {}).entries)
          if (e.key != 'sale') e.key: (e.value as num).toDouble(),
      },
      products = [
        for (final item in data['products'] as List)
          (name: item['name'] as String? ?? 'Produk', quantity: (item['qty'] as num).toInt()),
      ];

  double get total => cash + qris;
  int get itemsSold => products.fold(0, (sum, item) => sum + item.quantity);
  bool get canCheck => isToday;
  static String movementLabel(String kind) => switch (kind) {
    'incoming' => 'Transfer masuk',
    'outgoing' => 'Transfer keluar',
    'income' => 'Pemasukan',
    'expense' => 'Pengeluaran',
    'owner_withdrawal' => 'Penarikan owner',
    _ => kind,
  };
}
