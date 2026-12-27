enum AccountType {
  cash,
  bank,
  creditCard,
  eWallet,
  savings;

  static AccountType fromString(String value) {
    return AccountType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AccountType.bank,
    );
  }
}

class AccountModel {
  final String id;
  final String name;
  final AccountType type;
  final String? bankCode;
  final String? accountLast4;
  final String iconKey;
  final int colorValue;
  final double initialBalance;
  final bool includeInTotal;
  final int sortOrder;

  const AccountModel({
    required this.id,
    required this.name,
    required this.type,
    this.bankCode,
    this.accountLast4,
    required this.iconKey,
    required this.colorValue,
    this.initialBalance = 0,
    this.includeInTotal = true,
    this.sortOrder = 0,
  });

  AccountModel copyWith({
    String? id,
    String? name,
    AccountType? type,
    String? bankCode,
    String? accountLast4,
    String? iconKey,
    int? colorValue,
    double? initialBalance,
    bool? includeInTotal,
    int? sortOrder,
  }) {
    return AccountModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      bankCode: bankCode ?? this.bankCode,
      accountLast4: accountLast4 ?? this.accountLast4,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      initialBalance: initialBalance ?? this.initialBalance,
      includeInTotal: includeInTotal ?? this.includeInTotal,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'type': type.name,
    'bank_code': bankCode,
    'account_last4': accountLast4,
    'icon_key': iconKey,
    'color_value': colorValue,
    'initial_balance': initialBalance,
    'include_in_total': includeInTotal ? 1 : 0,
    'sort_order': sortOrder,
  };

  factory AccountModel.fromMap(Map<String, dynamic> map) => AccountModel(
    id: map['id'] as String,
    name: map['name'] as String,
    type: AccountType.fromString(map['type'] as String? ?? 'bank'),
    bankCode: map['bank_code'] as String?,
    accountLast4: map['account_last4'] as String?,
    iconKey: map['icon_key'] as String? ?? 'bank',
    colorValue: map['color_value'] as int? ?? 0xFF18181B,
    initialBalance: (map['initial_balance'] as num?)?.toDouble() ?? 0.0,
    includeInTotal: (map['include_in_total'] as int? ?? 1) == 1,
    sortOrder: map['sort_order'] as int? ?? 0,
  );
}
