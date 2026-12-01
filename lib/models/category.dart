class Category {
  final String id;
  String name;
  int order;
  final DateTime? deletedAt; // null = aktif, non-null = soft deleted

  Category({
    required this.id,
    required this.name,
    required this.order,
    this.deletedAt,
  });

  bool get isDeleted => deletedAt != null;

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] as String,
      name: json['name'] as String,
      order: (json['order'] as num).toInt(),
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'order': order,
      };
}
