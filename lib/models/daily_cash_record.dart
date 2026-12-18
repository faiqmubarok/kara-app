/// Model untuk 1 baris di tabel `daily_cash_records`.
class DailyCashRecord {
  static const defaultFloat = 100000.0;
  final String id;
  final DateTime businessDate;

  final double openingCash;
  final double? closingCashActual;
  final double? closingCashExpected;
  final double? cashVariance;
  final double? cashDeposited;
  final double floatCash;

  final bool isFinalized;
  final DateTime? finalizedAt;
  final String? finalizedBy;

  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  const DailyCashRecord({
    required this.id,
    required this.businessDate,
    required this.openingCash,
    this.closingCashActual,
    this.closingCashExpected,
    this.cashVariance,
    this.cashDeposited,
    required this.floatCash,
    required this.isFinalized,
    this.finalizedAt,
    this.finalizedBy,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DailyCashRecord.fromJson(Map<String, dynamic> j) => DailyCashRecord(
        id: j['id'] as String,
        businessDate: DateTime.parse(j['business_date'] as String),
        openingCash: (j['opening_cash'] as num?)?.toDouble() ?? 0,
        closingCashActual:
            (j['closing_cash_actual'] as num?)?.toDouble(),
        closingCashExpected:
            (j['closing_cash_expected'] as num?)?.toDouble(),
        cashVariance: (j['cash_variance'] as num?)?.toDouble(),
        cashDeposited: (j['cash_deposited'] as num?)?.toDouble(),
        floatCash: (j['float_cash'] as num?)?.toDouble() ?? defaultFloat,
        isFinalized: j['is_finalized'] as bool? ?? false,
        finalizedAt: j['finalized_at'] != null
            ? DateTime.parse(j['finalized_at'] as String)
            : null,
        finalizedBy: j['finalized_by'] as String?,
        notes: j['notes'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
      );

  /// Variance dengan tanda: positif = lebih, negatif = kurang
  double? get signedVariance {
    if (closingCashActual == null || closingCashExpected == null) return null;
    return closingCashActual! - closingCashExpected!;
  }

  bool get hasVariance => signedVariance != null && signedVariance! != 0;
}
