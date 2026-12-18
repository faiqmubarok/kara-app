// ─── Variant Option ───────────────────────────────────────────────────────────

class VariantOption {
  final String id;
  String name;
  double extraPrice;    // tambahan harga jual
  double extraCost;     // tambahan harga modal

  VariantOption({
    required this.id,
    required this.name,
    this.extraPrice = 0,
    this.extraCost = 0,
  });

  factory VariantOption.fromJson(Map<String, dynamic> j) => VariantOption(
        id: j['id'] as String,
        name: j['name'] as String,
        extraPrice: (j['extraPrice'] as num?)?.toDouble() ?? 0,
        extraCost: (j['extraCost'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'extraPrice': extraPrice,
        'extraCost': extraCost,
      };
}

// ─── Variant Group ────────────────────────────────────────────────────────────

class VariantGroup {
  final String id;
  String name;
  bool required;
  List<VariantOption> options;

  VariantGroup({
    required this.id,
    required this.name,
    this.required = false,
    required this.options,
  });

  factory VariantGroup.fromJson(Map<String, dynamic> j) => VariantGroup(
        id: j['id'] as String,
        name: j['name'] as String,
        required: j['required'] as bool? ?? false,
        options: (j['options'] as List)
            .map((o) => VariantOption.fromJson(o))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'required': required,
        'options': options.map((o) => o.toJson()).toList(),
      };
}

// ─── Add-on ───────────────────────────────────────────────────────────────────

class AddOn {
  final String id;
  String name;
  double price;      // harga jual add-on
  double costPrice;  // harga modal add-on

  AddOn({
    required this.id,
    required this.name,
    required this.price,
    this.costPrice = 0,
  });

  factory AddOn.fromJson(Map<String, dynamic> j) => AddOn(
        id: j['id'] as String,
        name: j['name'] as String,
        price: (j['price'] as num).toDouble(),
        costPrice: (j['costPrice'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'costPrice': costPrice,
      };
}

// ─── Product ──────────────────────────────────────────────────────────────────

class Product {
  final String id;
  final DateTime? createdAt;
  String name;
  String description;
  double price;       // harga jual
  double costPrice;   // harga modal (HPP)
  String? imageUrl;
  String? categoryId;
  List<VariantGroup> variantGroups;
  List<AddOn> addOns;

  // Legacy display helpers – not persisted to real storage
  final String? _emoji;
  String? get emoji => _emoji;

  final String? _tag;
  String? get tag => _tag;

  Product({
    required this.id,
    this.createdAt,
    required this.name,
    required this.description,
    required this.price,
    this.costPrice = 0,
    this.imageUrl,
    this.categoryId,
    this.variantGroups = const [],
    this.addOns = const [],
    String? emoji,
    String? tag,
    int stock = 0, // ignored legacy param
  })  : _emoji = emoji,
        _tag = tag;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'] as String,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '')?.toUtc(),
        name: j['name'] as String,
        description: j['description'] as String,
        price: (j['price'] as num).toDouble(),
        costPrice: (j['costPrice'] as num?)?.toDouble() ?? 0,
        imageUrl: j['imageUrl'] as String?,
        categoryId: j['categoryId'] as String?,
        variantGroups: (j['variantGroups'] as List? ?? [])
            .map((e) => VariantGroup.fromJson(e))
            .toList(),
        addOns: (j['addOns'] as List? ?? [])
            .map((e) => AddOn.fromJson(e))
            .toList(),
        emoji: j['emoji'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'price': price,
        'costPrice': costPrice,
        'imageUrl': imageUrl,
        'categoryId': categoryId,
        'variantGroups': variantGroups.map((v) => v.toJson()).toList(),
        'addOns': addOns.map((a) => a.toJson()).toList(),
      };
}
