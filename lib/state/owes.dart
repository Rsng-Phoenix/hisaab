// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

import '../data/owe.dart';
import '../data/store.dart';
import 'app_state.dart';

/// The "Owes me" list, kept as one small setting (it is notes, not money: no ledger rows).
extension Owes on AppState {
  static const _key = 'owes';

  /// Biggest first.
  List<Owe> get owes {
    final raw = setting(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = (jsonDecode(raw) as List).map((x) => Owe.fromJson(Map<String, Object?>.from(x as Map))).toList();
      return list..sort((a, b) => b.paise.compareTo(a.paise));
    } catch (_) {
      return const [];
    }
  }

  int get owedTotal => owes.fold(0, (a, o) => a + o.paise);

  /// Names used before, most recent first (tap to fill the name).
  List<String> get oweNames {
    final seen = <String>{};
    final recent = [...owes]..sort((a, b) => b.at.compareTo(a.at));
    return [
      for (final o in recent)
        if (seen.add(o.name.toLowerCase())) o.name,
    ];
  }

  /// Adds a new note, or updates the one with the same id. Same name again adds to it.
  Future<void> saveOwe({String? id, required String name, required int paise}) async {
    final list = [...owes];
    final clean = name.trim();
    final i = id == null ? -1 : list.indexWhere((o) => o.id == id);
    if (i >= 0) {
      list[i] = list[i].copyWith(name: clean, paise: paise);
    } else {
      final same = list.indexWhere((o) => o.name.toLowerCase() == clean.toLowerCase());
      if (same >= 0) {
        list[same] = list[same].copyWith(paise: list[same].paise + paise);
      } else {
        list.add(Owe(id: newGid(), name: clean, paise: paise, at: now()));
      }
    }
    await _write(list);
  }

  /// Paid back (or no longer owed): the note goes.
  Future<void> removeOwe(String id) => _write(owes.where((o) => o.id != id).toList());

  Future<void> _write(List<Owe> list) => setSetting(_key, jsonEncode([for (final o in list) o.toJson()]));
}
