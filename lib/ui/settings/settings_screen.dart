// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../widgets/brand.dart';
import 'data_page.dart';
import 'reminders_page.dart';
import 'security_page.dart';
import 'upi_page.dart';
import '../widgets/common.dart';

/// Shown in Settings and About. Kept equal to pubspec.yaml by a test (test/version_test.dart).
const appVersion = '1.12.0';

/// Settings home: a short list of categories. Each category opens its own page.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = context.pal;
    final prof = state.profile;
    final groups = <_Group>[
      _Group(
        Icons.person_rounded,
        p.mint,
        'Profile & income',
        '${rupees(prof.monthlyPaise)} a month · salary on day ${prof.salaryDay}',
        const _ProfilePage(),
      ),
      _Group(
        Icons.qr_code_2_rounded,
        p.mint,
        'Payments & UPI',
        state.upiIds.isEmpty ? 'Add your UPI IDs for one-tap QR' : '${state.upiIds.length} UPI IDs · QR',
        const UpiPage(),
      ),
      _Group(
        Icons.notifications_rounded,
        p.violet,
        'Reminders',
        state.reminderPrefs.on ? 'Bills ${state.reminderPrefs.billDays} days before · on' : 'Off',
        const RemindersPage(),
      ),
      _Group(
        Icons.lock_rounded,
        p.amber,
        'Security',
        state.lockOn ? 'App lock on' : 'App lock, hide in recents',
        const SecurityPage(),
      ),
      _Group(Icons.cloud_rounded, p.sky, 'Data & backup', 'Backup, restore, export, start fresh', const DataPage()),
      _Group(Icons.palette_rounded, p.violet, 'Appearance', _themeLabel(prof.themeMode), const _AppearancePage()),
      _Group(Icons.info_rounded, p.textDim, 'About', 'Hisaab $appVersion', const _AboutPage()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          FadeSlideIn(
            child: Panel(
              child: Row(
                children: [
                  Hero(
                    tag: 'avatar',
                    child: Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.mintSoft),
                      child: Text(
                        prof.name.trim().isEmpty ? '?' : prof.name.trim().characters.first.toUpperCase(),
                        style: ts(24, 800, p.mint),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(prof.name.isEmpty ? 'You' : prof.name, style: ts(19, 800, p.text)),
                        Text('${state.entries.length} entries in your ledger', style: ts(13, 500, p.textDim)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < groups.length; i++)
            FadeSlideIn(
              index: i + 1,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pressable(
                  scale: .98,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => groups[i].page)),
                  child: Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        IconBubble(icon: groups[i].icon, color: groups[i].color),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(groups[i].title, style: ts(15, 700, p.text)),
                              Text(
                                groups[i].sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(12.5, 500, p.textDim),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.textFaint),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 28),
          const Center(child: BlackWolfSignature()),
        ],
      ),
    );
  }
}

String _themeLabel(String m) => switch (m) {
  'dark' => 'Dark',
  'light' => 'Light',
  _ => 'Follows your phone',
};

class _Group {
  const _Group(this.icon, this.color, this.title, this.sub, this.page);
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  final Widget page;
}

/// Shared page scaffold for settings sub-pages.
class _SubPage extends StatelessWidget {
  const _SubPage({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [for (var i = 0; i < children.length; i++) FadeSlideIn(index: i, child: children[i])],
      ),
    );
  }
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage();

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  late final TextEditingController _name;
  late final TextEditingController _money;
  late int _day;

  @override
  void initState() {
    super.initState();
    final prof = AppScope.read(context).profile;
    _name = TextEditingController(text: prof.name);
    _money = TextEditingController(text: prof.monthlyPaise == 0 ? '' : paiseToTyped(prof.monthlyPaise));
    _day = prof.salaryDay;
  }

  @override
  void dispose() {
    _name.dispose();
    _money.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    await state.saveProfile(
      state.profile.copyWith(name: _name.text.trim(), monthlyPaise: parsePaise(_money.text.trim()), salaryDay: _day),
    );
    if (mounted) {
      toast(context, 'Saved');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _SubPage(
      title: 'Profile & income',
      children: [
        Text('Name', style: ts(13, 700, p.textDim)),
        const SizedBox(height: 6),
        TextField(controller: _name, style: ts(16, 600, p.text), textCapitalization: TextCapitalization.words),
        const SizedBox(height: 18),
        Text('Money you get each month (after tax)', style: ts(13, 700, p.textDim)),
        const SizedBox(height: 6),
        TextField(
          controller: _money,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?'))],
          style: ts(16, 600, p.text),
          decoration: InputDecoration(prefixText: '₹ ', prefixStyle: ts(16, 700, p.mint)),
        ),
        const SizedBox(height: 18),
        Text('Salary arrives on day', style: ts(13, 700, p.textDim)),
        const SizedBox(height: 6),
        DaySelector(value: _day, onChanged: (v) => setState(() => _day = v)),
        const SizedBox(height: 8),
        Text(
          'Your month runs from this day to the day before it next month. The full salary breakdown is in Plan > Income.',
          style: ts(12, 500, p.textFaint, height: 1.4),
        ),
        const SizedBox(height: 24),
        PrimaryButton(label: 'Save', icon: Icons.check_rounded, onTap: _save),
      ],
    );
  }
}

/// Horizontal 1-31 picker that keeps the chosen day centred.
class DaySelector extends StatefulWidget {
  const DaySelector({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<DaySelector> createState() => _DaySelectorState();
}

class _DaySelectorState extends State<DaySelector> {
  late final ScrollController _c = ScrollController(initialScrollOffset: ((widget.value - 3) * 52.0).clamp(0, 2000));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: 52,
      child: ListView.builder(
        controller: _c,
        scrollDirection: Axis.horizontal,
        itemCount: 31,
        itemBuilder: (_, i) {
          final d = i + 1;
          final on = d == widget.value;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Pressable(
              onTap: () => widget.onChanged(d),
              child: AnimatedContainer(
                duration: context.motion(200),
                width: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? p.mint : p.surface2, borderRadius: BorderRadius.circular(14)),
                child: Text('$d', style: ts(16, 750, on ? p.onMint : p.text)),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AppearancePage extends StatelessWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = context.pal;
    Widget option(String id, String label, IconData icon) {
      final on = state.profile.themeMode == id;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Pressable(
          onTap: () => state.saveProfile(state.profile.copyWith(themeMode: id)),
          child: AnimatedContainer(
            duration: context.motion(220),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: on ? p.mint.withValues(alpha: .12) : p.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? p.mint : p.line),
            ),
            child: Row(
              children: [
                Icon(icon, color: on ? p.mint : p.textDim),
                const SizedBox(width: 14),
                Expanded(child: Text(label, style: ts(15, 700, p.text))),
                AnimatedOpacity(
                  opacity: on ? 1 : 0,
                  duration: context.motion(200),
                  child: Icon(Icons.check_circle_rounded, color: p.mint),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return _SubPage(
      title: 'Appearance',
      children: [
        option('system', 'Follow my phone', Icons.brightness_auto_rounded),
        option('dark', 'Dark', Icons.dark_mode_rounded),
        option('light', 'Light', Icons.light_mode_rounded),
      ],
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return _SubPage(
      title: 'About',
      children: [
        const SizedBox(height: 20),
        const Center(child: HisaabLogo(size: 88, animate: true)),
        const SizedBox(height: 16),
        Center(child: Text('Hisaab', style: ts(26, 800, p.text))),
        Center(child: Text('Every rupee, settled.', style: ts(14, 600, p.textDim))),
        const SizedBox(height: 6),
        Center(child: Text('Version $appVersion', style: ts(12, 600, p.textFaint))),
        const SizedBox(height: 40),
        const Center(child: BlackWolfSignature()),
        const SizedBox(height: 10),
        // The signature above already says BlackWolf (™ is on its long-press); this line is just the year.
        Center(child: Text('© 2026 · All rights reserved', style: ts(11, 500, p.textFaint))),
      ],
    );
  }
}
