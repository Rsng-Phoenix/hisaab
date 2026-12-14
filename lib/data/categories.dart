// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import 'models.dart';

class Category {
  const Category(this.name, this.icon, this.color, {this.kinds = const {EntryKind.spent}});
  final String name;
  final IconData icon;
  final Color color;
  final Set<EntryKind> kinds;
}

const categories = <Category>[
  Category('Food', Icons.restaurant_rounded, Color(0xFFFF8A5B)),
  Category('Groceries', Icons.local_grocery_store_rounded, Color(0xFF7BD389)),
  Category('Quick commerce', Icons.delivery_dining_rounded, Color(0xFFFFB020)),
  Category('Travel', Icons.directions_car_filled_rounded, Color(0xFF5AB4FF)),
  Category('Shopping', Icons.shopping_bag_rounded, Color(0xFFFF6FB5)),
  Category('Bills', Icons.receipt_long_rounded, Color(0xFFFFC857)),
  Category('Rent', Icons.home_rounded, Color(0xFFA594FF)),
  Category('Fuel', Icons.local_gas_station_rounded, Color(0xFFFF9F43)),
  Category('Health', Icons.favorite_rounded, Color(0xFFFF6B6B)),
  Category('Fun', Icons.sports_esports_rounded, Color(0xFF8C7BFF)),
  Category('Subscriptions', Icons.autorenew_rounded, Color(0xFF4DD4E8)),
  Category('Education', Icons.school_rounded, Color(0xFF6EC1FF)),
  Category('Gifts', Icons.card_giftcard_rounded, Color(0xFFFF7EB3)),
  Category('Family', Icons.people_alt_rounded, Color(0xFFF2B880)),
  Category(
    'Other',
    Icons.category_rounded,
    Color(0xFF9099A8),
    kinds: {EntryKind.spent, EntryKind.received, EntryKind.moved},
  ),
  Category('Salary', Icons.work_rounded, Color(0xFF3BE3A6), kinds: {EntryKind.received}),
  Category('Refund', Icons.undo_rounded, Color(0xFF7BD389), kinds: {EntryKind.received}),
  Category('Cashback', Icons.redeem_rounded, Color(0xFF4DD4E8), kinds: {EntryKind.received}),
  Category('Interest', Icons.trending_up_rounded, Color(0xFFA594FF), kinds: {EntryKind.received}),
  Category('Savings', Icons.savings_rounded, Color(0xFF5AB4FF), kinds: {EntryKind.moved}),
  Category('Investment', Icons.show_chart_rounded, Color(0xFFA594FF), kinds: {EntryKind.moved}),
  Category('Emergency fund', Icons.shield_rounded, Color(0xFF3BE3A6), kinds: {EntryKind.moved}),
  Category('Carried over', Icons.redo_rounded, Color(0xFF3BE3A6), kinds: {EntryKind.received, EntryKind.spent}),
  Category(notTrackedCategory, Icons.tune_rounded, Color(0xFF9AA4B2), kinds: {EntryKind.spent, EntryKind.received}),
  Category('Goal', Icons.flag_rounded, Color(0xFFA594FF), kinds: {EntryKind.moved}),
  Category(depositCategory, Icons.key_rounded, Color(0xFFA594FF), kinds: {EntryKind.moved, EntryKind.spent}),
  Category('Deposit back', Icons.assignment_return_rounded, Color(0xFF3BE3A6), kinds: {EntryKind.received}),
  Category('Family support', Icons.family_restroom_rounded, Color(0xFFF2B880), kinds: {EntryKind.received}),
  Category(openingCategory, Icons.history_edu_rounded, Color(0xFF9099A8), kinds: {}),
];

/// Money paid as a deposit (room, purifier). It comes back later, so it is neither spending nor savings.
const depositCategory = 'Deposit';

/// The gap between what the app counted and what you really have (Home > Left to spend > set it).
const notTrackedCategory = 'Not tracked';

/// Balances brought in from before Hisaab (PhonePe, old loans). They never count as this period's money.
const openingCategory = 'Opening balance';

/// Names that always mean a category, before you've taught Hisaab anything.
const _known = <String, String>{
  'blinkit': 'Quick commerce',
  'zepto': 'Quick commerce',
  'instamart': 'Quick commerce',
  'swiggy instamart': 'Quick commerce',
  'bigbasket': 'Quick commerce',
  'amazon now': 'Quick commerce',
  'flipkart minutes': 'Quick commerce',
  'swiggy': 'Food',
  'zomato': 'Food',
  'district': 'Food',
  'dominos': 'Food',
  'kfc': 'Food',
  'uber': 'Travel',
  'ola': 'Travel',
  'rapido': 'Travel',
  'porter': 'Travel',
  'petrol': 'Fuel',
  'netflix': 'Subscriptions',
  'prime': 'Subscriptions',
  'youtube': 'Subscriptions',
  'apollo': 'Health',
  'pharmacy': 'Health',
  'rent': 'Rent',
  'electricity': 'Bills',
  'wifi': 'Bills',
  // Clothes, shoes and shops.
  'myntra': 'Shopping',
  'ajio': 'Shopping',
  'meesho': 'Shopping',
  'nykaa': 'Shopping',
  'decathlon': 'Shopping',
  'h&m': 'Shopping',
  'zara': 'Shopping',
  'uniqlo': 'Shopping',
  'westside': 'Shopping',
  'pantaloons': 'Shopping',
  'max fashion': 'Shopping',
  'lifestyle': 'Shopping',
  'shoppers stop': 'Shopping',
  'trends': 'Shopping',
  'flipkart': 'Shopping',
  'shorts': 'Shopping',
  'shirt': 'Shopping',
  't-shirt': 'Shopping',
  'tshirt': 'Shopping',
  'jeans': 'Shopping',
  'trouser': 'Shopping',
  'pant': 'Shopping',
  'jacket': 'Shopping',
  'hoodie': 'Shopping',
  'kurta': 'Shopping',
  'dress': 'Shopping',
  'shoes': 'Shopping',
  'sneakers': 'Shopping',
  'slippers': 'Shopping',
  'sandals': 'Shopping',
  'socks': 'Shopping',
  'clothes': 'Shopping',
  'bag': 'Shopping',
};

/// Category for a well-known name ("blinkit order" -> Quick commerce, "2 shorts" -> Shopping), or null.
/// Whole words only (plural allowed), so "ola" never matches "cola" and "pant" never matches "participant".
String? knownCategory(String title) {
  final t = title.toLowerCase();
  String? best;
  var len = 0;
  _known.forEach((k, v) {
    if (k.length > len && _wordPattern(k).hasMatch(t)) {
      best = v;
      len = k.length;
    }
  });
  return best;
}

final _patterns = <String, RegExp>{};
RegExp _wordPattern(String k) =>
    _patterns.putIfAbsent(k, () => RegExp('(^|[^a-z0-9])${RegExp.escape(k)}(s|es)?(\$|[^a-z0-9])'));

Category categoryNamed(String name) =>
    categories.firstWhere((c) => c.name == name, orElse: () => categories.firstWhere((c) => c.name == 'Other'));

List<Category> categoriesFor(EntryKind k) => categories.where((c) => c.kinds.contains(k)).toList();

String defaultCategory(EntryKind k) => switch (k) {
  EntryKind.spent => 'Food',
  EntryKind.received => 'Salary',
  EntryKind.moved => 'Savings',
};

class Method {
  const Method(this.name, this.icon);
  final String name;
  final IconData icon;
}

/// How you paid. Your UPI apps by name, plus a plain "UPI" for anything else.
const methods = <Method>[
  Method('PhonePe', Icons.account_balance_wallet_rounded),
  Method('GPay', Icons.qr_code_scanner_rounded),
  Method('POP', Icons.bolt_rounded),
  Method('Amazon Pay', Icons.shopping_cart_rounded),
  Method('UPI', Icons.qr_code_2_rounded),
  Method('Cash', Icons.payments_rounded),
  Method('Card', Icons.credit_card_rounded),
  Method('Bank', Icons.account_balance_rounded),
];

Method methodNamed(String n) =>
    methods.firstWhere((m) => m.name == n, orElse: () => methods.firstWhere((m) => m.name == 'UPI'));
