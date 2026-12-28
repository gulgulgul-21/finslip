class ExpenseFolderModel {
  final String id;
  final String name;
  final String iconKey;
  final int colorValue;
  final DateTime createdAt;

  const ExpenseFolderModel({
    required this.id,
    required this.name,
    this.iconKey = 'folder',
    this.colorValue = 0xFF10B981,
    required this.createdAt,
  });

  ExpenseFolderModel copyWith({
    String? id,
    String? name,
    String? iconKey,
    int? colorValue,
    DateTime? createdAt,
  }) {
    return ExpenseFolderModel(
      id: id ?? this.id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'icon_key': iconKey,
    'color_value': colorValue,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory ExpenseFolderModel.fromMap(Map<String, dynamic> map) =>
      ExpenseFolderModel(
        id: map['id'] as String,
        name: map['name'] as String,
        iconKey: map['icon_key'] as String? ?? 'folder',
        colorValue: map['color_value'] as int? ?? 0xFF10B981,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          map['created_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
}
