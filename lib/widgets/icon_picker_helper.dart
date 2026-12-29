import 'package:material_ui/material_ui.dart';

/// Maps semantic icon keys to constant Material Icons so release builds
/// preserve full icon tree-shaking compatibility.
class AppIcons {
  static const Map<String, IconData> icons = {
    // Expense categories
    'food': Icons.restaurant_rounded,
    'coffee': Icons.local_cafe_rounded,
    'transport': Icons.directions_car_rounded,
    'transit': Icons.train_rounded,
    'fuel': Icons.local_gas_station_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'groceries': Icons.local_grocery_store_rounded,
    'bills': Icons.receipt_long_rounded,
    'utilities': Icons.bolt_rounded,
    'housing': Icons.home_rounded,
    'health': Icons.medical_services_rounded,
    'fitness': Icons.fitness_center_rounded,
    'entertainment': Icons.movie_rounded,
    'travel': Icons.flight_takeoff_rounded,
    'education': Icons.school_rounded,
    'family': Icons.family_restroom_rounded,
    'pets': Icons.pets_rounded,
    'gift': Icons.card_giftcard_rounded,
    'subscription': Icons.subscriptions_rounded,
    'transfer_out': Icons.swap_horiz_rounded,
    'other_expense': Icons.category_rounded,

    // Income & Investment categories
    'salary': Icons.work_rounded,
    'bonus': Icons.workspace_premium_rounded,
    'freelance': Icons.laptop_mac_rounded,
    'business': Icons.storefront_rounded,
    'investment': Icons.trending_up_rounded,
    'us_stock': Icons.show_chart_rounded,
    'currency': Icons.currency_exchange_rounded,
    'gold': Icons.diamond_rounded,
    'crypto': Icons.currency_bitcoin_rounded,
    'dividend': Icons.savings_rounded,
    'refund': Icons.replay_rounded,
    'other_income': Icons.attach_money_rounded,

    // Accounts / Wallets
    'cash': Icons.payments_rounded,
    'bank': Icons.account_balance_rounded,
    'credit_card': Icons.credit_card_rounded,
    'ewallet': Icons.account_balance_wallet_rounded,
    'savings': Icons.savings_rounded,

    // Goals & Folders
    'emergency': Icons.shield_rounded,
    'laptop': Icons.devices_rounded,
    'car': Icons.directions_car_filled_rounded,
    'house': Icons.villa_rounded,
    'vacation': Icons.beach_access_rounded,
    'star': Icons.auto_awesome_rounded,
    'folder': Icons.folder_rounded,
    'mountain': Icons.landscape_rounded,
    'event': Icons.celebration_rounded,
  };

  static IconData fromKey(String key) {
    return icons[key] ?? Icons.category_rounded;
  }

  static const List<String> categoryKeys = [
    'food',
    'coffee',
    'transport',
    'transit',
    'fuel',
    'shopping',
    'groceries',
    'bills',
    'utilities',
    'housing',
    'health',
    'fitness',
    'entertainment',
    'travel',
    'education',
    'family',
    'pets',
    'gift',
    'subscription',
    'salary',
    'bonus',
    'freelance',
    'business',
    'us_stock',
    'investment',
    'currency',
    'gold',
    'crypto',
    'savings',
    'dividend',
    'refund',
    'other_income',
    'other_expense',
  ];

  static const List<String> accountKeys = [
    'bank',
    'cash',
    'ewallet',
    'credit_card',
    'savings',
    'investment',
  ];

  static const List<String> goalKeys = [
    'emergency',
    'vacation',
    'laptop',
    'car',
    'house',
    'star',
    'savings',
    'education',
  ];

  static const List<String> folderKeys = [
    'folder',
    'us_stock',
    'investment',
    'currency',
    'travel',
    'vacation',
    'mountain',
    'car',
    'event',
    'food',
    'shopping',
    'gift',
    'star',
  ];
}
