// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

/// Icons a plan item can use. Stored by key (never by code point) so icon tree-shaking stays safe.
const planIcons = <String, IconData>{
  'wifi': Icons.wifi_rounded,
  'router': Icons.router_rounded,
  'bike': Icons.two_wheeler_rounded,
  'car': Icons.directions_car_filled_rounded,
  'service': Icons.build_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'game': Icons.sports_esports_rounded,
  'phone': Icons.smartphone_rounded,
  'sim': Icons.sim_card_rounded,
  'tv': Icons.tv_rounded,
  'music': Icons.music_note_rounded,
  'movie': Icons.movie_rounded,
  'cloud': Icons.cloud_rounded,
  'laptop': Icons.laptop_mac_rounded,
  'headphones': Icons.headphones_rounded,
  'gym': Icons.fitness_center_rounded,
  'health': Icons.health_and_safety_rounded,
  'medical': Icons.medical_services_rounded,
  'insurance': Icons.security_rounded,
  'home': Icons.home_rounded,
  'power': Icons.bolt_rounded,
  'water': Icons.water_drop_rounded,
  'gas': Icons.local_fire_department_rounded,
  'laundry': Icons.local_laundry_service_rounded,
  'cleaning': Icons.cleaning_services_rounded,
  'school': Icons.school_rounded,
  'book': Icons.menu_book_rounded,
  'food': Icons.restaurant_rounded,
  'coffee': Icons.coffee_rounded,
  'groceries': Icons.local_grocery_store_rounded,
  'shopping': Icons.shopping_bag_rounded,
  'clothes': Icons.checkroom_rounded,
  'haircut': Icons.content_cut_rounded,
  'spa': Icons.spa_rounded,
  'gift': Icons.card_giftcard_rounded,
  'cake': Icons.cake_rounded,
  'party': Icons.celebration_rounded,
  'travel': Icons.flight_takeoff_rounded,
  'beach': Icons.beach_access_rounded,
  'pet': Icons.pets_rounded,
  'baby': Icons.child_friendly_rounded,
  'family': Icons.family_restroom_rounded,
  'savings': Icons.savings_rounded,
  'card': Icons.credit_card_rounded,
  'bank': Icons.account_balance_rounded,
  'invest': Icons.show_chart_rounded,
  'diamond': Icons.diamond_rounded,
  'watch': Icons.watch_rounded,
  'camera': Icons.photo_camera_rounded,
  'charity': Icons.volunteer_activism_rounded,
  'star': Icons.star_rounded,
  'other': Icons.category_rounded,
};

IconData planIcon(String key) => planIcons[key] ?? Icons.category_rounded;

const planColors = <int>[
  0xFF3BE3A6, // mint
  0xFF5AB4FF, // sky
  0xFFA594FF, // violet
  0xFFFF6FB5, // pink
  0xFFFF6B6B, // coral
  0xFFFF9F43, // orange
  0xFFFFC857, // amber
  0xFF7BD389, // green
  0xFF4DD4E8, // cyan
  0xFFB0B8C4, // grey
];

/// Words in a name that point to an icon, so "ACT WiFi" or "Bike service" picks one by itself.
/// First match wins, so the more specific words come first.
const _iconWords = <String, List<String>>{
  'service': ['bike service', 'car service', 'servicing'],
  'wifi': ['wifi', 'wi-fi', 'broadband', 'internet', 'act ', 'airtel', 'jio fiber', 'bsnl'],
  'insurance': ['insurance', 'policy', 'lic'],
  'home': ['rent', 'room', 'house', 'flat', 'maintenance'],
  'movie': ['prime', 'youtube', 'netflix', 'hotstar', 'ott', 'movie'],
  'music': ['spotify', 'music', 'gaana'],
  'water': ['water', 'livpure', 'purifier'],
  'power': ['power', 'electricity', 'electric', 'bescom'],
  'gas': ['gas', 'cylinder', 'lpg'],
  'phone': ['phone', 'mobile', 'recharge'],
  'game': ['game', 'skin', 'battle pass', 'valorant', 'bgmi', 'steam'],
  'bike': ['bike', 'scooty', 'scooter'],
  'car': ['car'],
  'fuel': ['fuel', 'petrol', 'diesel'],
  'gym': ['gym', 'fitness'],
  'cloud': ['icloud', 'google one', 'storage', 'cloud'],
  'groceries': ['grocery', 'groceries', 'kitty'],
  'school': ['fees', 'course', 'college', 'school'],
  'travel': ['trip', 'flight', 'travel', 'holiday'],
  'gift': ['gift', 'birthday'],
  'invest': ['sip', 'mutual fund', 'stocks'],
  'medical': ['doctor', 'medicine', 'hospital'],
};

/// The icon a name suggests, or null if nothing matches.
String? iconForName(String name) {
  final n = '${name.toLowerCase()} ';
  for (final e in _iconWords.entries) {
    if (e.value.any(n.contains)) return e.key;
  }
  return null;
}
