enum CategoryKind {
  expense,
  income,
  invest;

  static CategoryKind fromString(String value) {
    return CategoryKind.values.firstWhere(
      (e) => e.name == value,
      orElse: () => CategoryKind.expense,
    );
  }
}

class CategoryModel {
  final String id;
  final String nameTh;
  final String nameEn;
  final CategoryKind kind;
  final String iconKey;
  final int colorValue;
  final bool isDefault;
  final int sortOrder;

  const CategoryModel({
    required this.id,
    required this.nameTh,
    required this.nameEn,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    this.isDefault = false,
    this.sortOrder = 0,
  });

  String displayName(bool isThai) => isThai ? nameTh : nameEn;

  CategoryModel copyWith({
    String? id,
    String? nameTh,
    String? nameEn,
    CategoryKind? kind,
    String? iconKey,
    int? colorValue,
    bool? isDefault,
    int? sortOrder,
  }) {
    return CategoryModel(
      id: id ?? this.id,
      nameTh: nameTh ?? this.nameTh,
      nameEn: nameEn ?? this.nameEn,
      kind: kind ?? this.kind,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      isDefault: isDefault ?? this.isDefault,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name_th': nameTh,
    'name_en': nameEn,
    'kind': kind.name,
    'icon_key': iconKey,
    'color_value': colorValue,
    'is_default': isDefault ? 1 : 0,
    'sort_order': sortOrder,
  };

  factory CategoryModel.fromMap(Map<String, dynamic> map) => CategoryModel(
    id: map['id'] as String,
    nameTh: map['name_th'] as String,
    nameEn: map['name_en'] as String,
    kind: CategoryKind.fromString(map['kind'] as String? ?? 'expense'),
    iconKey: map['icon_key'] as String? ?? 'other_expense',
    colorValue: map['color_value'] as int? ?? 0xFF6366F1,
    isDefault: (map['is_default'] as int? ?? 0) == 1,
    sortOrder: map['sort_order'] as int? ?? 0,
  );
}
