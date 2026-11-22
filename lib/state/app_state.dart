// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import '../data/categories.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../logic/period.dart';

class PeriodTotals {
  const PeriodTotals({required this.income, required this.received, required this.spent, required this.moved});
  final int income; // planned monthly money
  final int received; // extra money logged as Received in the period
  final int spent;
  final int moved; // moved to savings / investments
  int get available => income + received;
  int get left => available - spent - moved;
}

class AppState extends ChangeNotifier {
  AppState(this.store, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LedgerStore store;
  final DateTime Function() _clock;
  DateTime now() => _clock();

  Profile profile = const Profile();
  List<Entry> entries = const [];
  bool ready = false;

  /// Bumped whenever an entry is saved, so widgets can play a "just changed" animation.
  int lastSavedTick = 0;
  String? lastSavedGid;

  Future<void> load() async {
    profile = Profile.fromKv(await store.readKv());
    entries = await store.currentEntries();
    ready = true;
    notifyListeners();
  }

  ThemeMode get themeMode => switch (profile.themeMode) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => ThemeMode.system,
  };

  Future<void> saveProfile(Profile p) async {
    profile = p;
    await store.writeKv(p.toKv());
    notifyListeners();
  }

  Period get currentPeriod => Period.containing(now(), profile.salaryDay);

  List<Entry> entriesIn(Period p) => entries.where((e) => p.contains(e.at)).toList();

  PeriodTotals totals(Period p) {
    var received = 0, spent = 0, moved = 0;
    for (final e in entries) {
      if (e.voided || !p.contains(e.at)) continue;
      switch (e.kind) {
        case EntryKind.spent:
          spent += e.paise;
        case EntryKind.received:
          received += e.paise;
        case EntryKind.moved:
          moved += e.paise;
      }
    }
    return PeriodTotals(income: profile.monthlyPaise, received: received, spent: spent, moved: moved);
  }

  /// Spending per category in a period, biggest first.
  List<MapEntry<String, int>> byCategory(Period p) {
    final m = <String, int>{};
    for (final e in entries) {
      if (e.voided || e.kind != EntryKind.spent || !p.contains(e.at)) continue;
      m[e.category] = (m[e.category] ?? 0) + e.paise;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  /// Next reminder that hasn't happened yet.
  Entry? get nextUp {
    final t = now();
    Entry? best;
    for (final e in entries) {
      final r = e.remindAt;
      if (e.voided || r == null || r.isBefore(t)) continue;
      if (best == null || r.isBefore(best.remindAt!)) best = e;
    }
    return best;
  }

  /// Category the user last picked for a name like this one (learned, case-insensitive).
  String? suggestCategory(String title, EntryKind kind) {
    final key = title.trim().toLowerCase();
    if (key.length < 2) return null;
    for (final e in entries) {
      if (e.kind == kind && e.title.trim().toLowerCase() == key) return e.category;
    }
    for (final e in entries) {
      if (e.kind == kind && e.title.trim().toLowerCase().startsWith(key)) return e.category;
    }
    final hit = categoriesFor(kind).where((c) => c.name.toLowerCase().startsWith(key));
    return hit.isEmpty ? null : hit.first.name;
  }

  /// Most used payment method (default for new entries).
  String get usualMethod {
    final count = <String, int>{};
    for (final e in entries.take(50)) {
      count[e.method] = (count[e.method] ?? 0) + 1;
    }
    if (count.isEmpty) return 'UPI';
    return (count.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }

  Future<Entry> add(Entry e) async {
    final saved = await store.add(e);
    entries = await store.currentEntries();
    lastSavedGid = saved.gid;
    lastSavedTick++;
    notifyListeners();
    return saved;
  }

  Future<Entry> revise(Entry e) async {
    final saved = await store.revise(e);
    entries = await store.currentEntries();
    lastSavedGid = saved.gid;
    lastSavedTick++;
    notifyListeners();
    return saved;
  }

  Future<Entry> setVoid(Entry e, bool voided) => revise(e.copyWith(voided: voided));

  Future<List<Entry>> history(String gid) => store.history(gid);

  Entry? byGid(String gid) {
    for (final e in entries) {
      if (e.gid == gid) return e;
    }
    return null;
  }
}

/// Makes [AppState] reachable from any widget: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Read without subscribing to rebuilds (for callbacks).
  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}
