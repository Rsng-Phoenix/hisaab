// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:convert';

/// payment: bills / subscriptions / things you save up for. goal: saving towards a target.
/// deposit: money parked somewhere that comes back (room deposit, water purifier deposit).
enum PlanType { payment, goal, deposit }

/// Something you pay again and again (WiFi every 3 months, bike service, a game skin twice a year)
/// or a one-off thing you are saving up for (goal). Plan items are settings, not ledger rows:
/// they can be edited; removing one only archives it. Money actually paid is always a ledger entry
/// with [Entry.link] = [id].
class PlanItem {
  const PlanItem({
    required this.id,
    this.type = PlanType.payment,
    required this.name,
    required this.icon,
    required this.color,
    required this.paise,
    this.cycleMonths = 1,
    required this.nextDue,
    this.spread = true,
    this.category = 'Bills',
    this.archived = false,
    required this.createdAt,
    this.note = '',
    this.splitWith = const [],
    this.splitGroup,
    this.renews = true,
    this.keep = 0,
    this.remindDays,
  });

  final String id;
  final PlanType type;
  final String name;
  final String icon; // key into planIcons
  final int color; // ARGB
  final int paise;

  /// 0 = once, otherwise repeats every N months.
  final int cycleMonths;

  /// Next date this has to be paid (payment) / target date (goal).
  final DateTime nextDue;

  /// Save up for it a little every month instead of taking the whole amount in the month it's due.
  final bool spread;
  final String category;
  final bool archived;
  final DateTime createdAt;
  final String note;

  /// Other people sharing this bill / deposit equally with you (empty = only you).
  final List<String> splitWith;

  /// Group the shared bill belongs to (payments get recorded in that group).
  final String? splitGroup;

  /// false = prepaid plan that simply ends on [nextDue] (no renewal, nothing to save for).
  final bool renews;

  /// Deposits: how much of it the other side keeps when you leave (e.g. one month's rent).
  final int keep;

  /// Reminder for this bill: null = follow Settings > Reminders, -1 = none, otherwise days before.
  final int? remindDays;

  /// Deposits: what comes back to you (after [keep], your equal share).
  int get myRefund {
    final back = paise - keep;
    if (back <= 0) return 0;
    final n = splitWith.length + 1;
    return back ~/ n;
  }

  bool get repeats => cycleMonths > 0;
  bool get isGoal => type == PlanType.goal;
  bool get isDeposit => type == PlanType.deposit;
  bool get isPayment => type == PlanType.payment;
  bool get shared => splitWith.isNotEmpty;

  /// Your part of the amount when it's shared equally (rounded up to the rupee).
  int get myPaise {
    if (splitWith.isEmpty) return paise;
    final n = splitWith.length + 1;
    return ((paise / n / 100).ceil()) * 100;
  }

  PlanItem copyWith({
    PlanType? type,
    String? name,
    String? icon,
    int? color,
    int? paise,
    int? cycleMonths,
    DateTime? nextDue,
    bool? spread,
    String? category,
    bool? archived,
    String? note,
    List<String>? splitWith,
    String? splitGroup,
    bool clearSplitGroup = false,
    bool? renews,
    int? keep,
    int? remindDays,
    bool clearRemind = false,
  }) => PlanItem(
    id: id,
    type: type ?? this.type,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    paise: paise ?? this.paise,
    cycleMonths: cycleMonths ?? this.cycleMonths,
    nextDue: nextDue ?? this.nextDue,
    spread: spread ?? this.spread,
    category: category ?? this.category,
    archived: archived ?? this.archived,
    createdAt: createdAt,
    note: note ?? this.note,
    splitWith: splitWith ?? this.splitWith,
    splitGroup: clearSplitGroup ? null : (splitGroup ?? this.splitGroup),
    renews: renews ?? this.renews,
    keep: keep ?? this.keep,
    remindDays: clearRemind ? null : (remindDays ?? this.remindDays),
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'type': type.name,
    'name': name,
    'icon': icon,
    'color': color,
    'paise': paise,
    'cycle_months': cycleMonths,
    'next_due': nextDue.millisecondsSinceEpoch,
    'spread': spread ? 1 : 0,
    'category': category,
    'archived': archived ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
    'note': note,
    'split_with': jsonEncode(splitWith),
    'split_group': splitGroup,
    'renews': renews ? 1 : 0,
    'keep': keep,
    'remind': remindDays,
  };

  static PlanItem fromRow(Map<String, Object?> r) => PlanItem(
    id: r['id'] as String,
    type: PlanType.values.firstWhere((t) => t.name == r['type'], orElse: () => PlanType.payment),
    name: r['name'] as String,
    icon: r['icon'] as String,
    color: r['color'] as int,
    paise: r['paise'] as int,
    cycleMonths: r['cycle_months'] as int,
    nextDue: DateTime.fromMillisecondsSinceEpoch(r['next_due'] as int),
    spread: (r['spread'] as int) == 1,
    category: r['category'] as String,
    archived: (r['archived'] as int) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
    note: r['note'] as String,
    splitWith: r['split_with'] == null
        ? const []
        : (jsonDecode(r['split_with'] as String) as List<dynamic>).cast<String>(),
    splitGroup: r['split_group'] as String?,
    renews: (r['renews'] as int? ?? 1) == 1,
    keep: r['keep'] as int? ?? 0,
    remindDays: r['remind'] as int?,
  );
}

/// One line of the salary breakdown: earnings add, deductions (PF, tax...) subtract.
class SalaryLine {
  const SalaryLine(this.name, this.paise, {this.deduction = false});
  final String name;
  final int paise;
  final bool deduction;

  Map<String, Object> toJson() => {'n': name, 'p': paise, 'd': deduction};
  static SalaryLine fromJson(Map<String, dynamic> j) =>
      SalaryLine(j['n'] as String, j['p'] as int, deduction: j['d'] as bool? ?? false);
}

/// One-tap quick add ("Chai ₹20").
class Shortcut {
  const Shortcut({required this.title, required this.paise, required this.category, required this.method});
  final String title;
  final int paise;
  final String category;
  final String method;

  Map<String, Object> toJson() => {'t': title, 'p': paise, 'c': category, 'm': method};
  static Shortcut fromJson(Map<String, dynamic> j) =>
      Shortcut(title: j['t'] as String, paise: j['p'] as int, category: j['c'] as String, method: j['m'] as String);
}

/// The user's money plan: salary breakdown (optional), savings target, category budgets, shortcuts.
/// Stored as JSON in the kv table.
class MoneyPlan {
  const MoneyPlan({
    this.salary = const [],
    this.saveTarget = 0,
    this.budgets = const {},
    this.shortcuts = const [],
    this.rollover = true,
    this.startBalance = 0,
  });

  final List<SalaryLine> salary;
  final int saveTarget;
  final Map<String, int> budgets;
  final List<Shortcut> shortcuts;

  /// Unspent daily money carries into the next days (true) or resets each day (false).
  final bool rollover;

  /// Money you actually had when you started mid-period (used instead of salary for that first period).
  final int startBalance;

  int get salaryNet => salary.fold(0, (a, l) => a + (l.deduction ? -l.paise : l.paise));
  int get salaryGross => salary.where((l) => !l.deduction).fold(0, (a, l) => a + l.paise);

  MoneyPlan copyWith({
    List<SalaryLine>? salary,
    int? saveTarget,
    Map<String, int>? budgets,
    List<Shortcut>? shortcuts,
    bool? rollover,
    int? startBalance,
  }) => MoneyPlan(
    salary: salary ?? this.salary,
    saveTarget: saveTarget ?? this.saveTarget,
    budgets: budgets ?? this.budgets,
    shortcuts: shortcuts ?? this.shortcuts,
    rollover: rollover ?? this.rollover,
    startBalance: startBalance ?? this.startBalance,
  );

  Map<String, String> toKv() => {
    'plan.salary': jsonEncode(salary.map((e) => e.toJson()).toList()),
    'plan.saveTarget': '$saveTarget',
    'plan.budgets': jsonEncode(budgets),
    'plan.shortcuts': jsonEncode(shortcuts.map((e) => e.toJson()).toList()),
    'plan.rollover': rollover ? '1' : '0',
    'plan.startBalance': '$startBalance',
  };

  static MoneyPlan fromKv(Map<String, String> kv) {
    List<dynamic> list(String k) {
      try {
        return (jsonDecode(kv[k] ?? '[]') as List<dynamic>);
      } catch (_) {
        return const [];
      }
    }

    Map<String, int> budgets = {};
    try {
      budgets = (jsonDecode(kv['plan.budgets'] ?? '{}') as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
    } catch (_) {}
    return MoneyPlan(
      salary: list('plan.salary').map((e) => SalaryLine.fromJson(e as Map<String, dynamic>)).toList(),
      saveTarget: int.tryParse(kv['plan.saveTarget'] ?? '') ?? 0,
      budgets: budgets,
      shortcuts: list('plan.shortcuts').map((e) => Shortcut.fromJson(e as Map<String, dynamic>)).toList(),
      rollover: kv['plan.rollover'] != '0',
      startBalance: int.tryParse(kv['plan.startBalance'] ?? '') ?? 0,
    );
  }
}

/// A closed period ("start fresh"). Append-only, like the ledger.
class PeriodClose {
  const PeriodClose({
    required this.start,
    required this.end,
    required this.closedAt,
    required this.income,
    required this.spent,
    required this.saved,
    required this.left,
    required this.action,
  });

  final DateTime start;
  final DateTime end;
  final DateTime closedAt;
  final int income;
  final int spent;
  final int saved;
  final int left;

  /// What happened to the money left: 'carry' (into next period), 'save' (moved to savings), 'none'.
  final String action;

  Map<String, Object?> toRow() => {
    'start_at': start.millisecondsSinceEpoch,
    'end_at': end.millisecondsSinceEpoch,
    'closed_at': closedAt.millisecondsSinceEpoch,
    'income': income,
    'spent': spent,
    'saved': saved,
    'left_over': left,
    'action': action,
  };

  static PeriodClose fromRow(Map<String, Object?> r) => PeriodClose(
    start: DateTime.fromMillisecondsSinceEpoch(r['start_at'] as int),
    end: DateTime.fromMillisecondsSinceEpoch(r['end_at'] as int),
    closedAt: DateTime.fromMillisecondsSinceEpoch(r['closed_at'] as int),
    income: r['income'] as int,
    spent: r['spent'] as int,
    saved: r['saved'] as int,
    left: r['left_over'] as int,
    action: r['action'] as String,
  );
}
