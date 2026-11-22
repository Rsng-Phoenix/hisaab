// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/money.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../theme/theme.dart';
import '../settings/data_page.dart' show restoreFromFile;
import '../settings/settings_screen.dart' show DaySelector;
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/effects.dart';

/// First run: welcome, name, monthly money + salary day. Three short pages.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  final _name = TextEditingController();
  final _money = TextEditingController();
  int _page = 0;
  int _day = 1;

  @override
  void dispose() {
    _pages.dispose();
    _name.dispose();
    _money.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (_page < 2) {
      _pages.nextPage(duration: context.motion(420), curve: Curves.easeOutCubic);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    Haptics.mediumImpact();
    final state = AppScope.read(context);
    await state.saveProfile(
      state.profile.copyWith(
        name: _name.text.trim(),
        monthlyPaise: parsePaise(_money.text.trim()),
        salaryDay: _day,
        onboarded: true,
        since: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final canGo = switch (_page) {
      1 => _name.text.trim().isNotEmpty,
      _ => true,
    };
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: context.motion(300),
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i <= _page ? p.accent : p.surface2,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _Page(
                    children: [
                      const Spacer(),
                      const Center(child: HisaabLogo(size: 112, animate: true)),
                      const SizedBox(height: 32),
                      Text('Hisaab', textAlign: TextAlign.center, style: ts(40, 800, p.text, spacing: -1)),
                      const SizedBox(height: 8),
                      Text(
                        'Every rupee, settled.\nSpends, savings, who owes whom — one clean ledger.',
                        textAlign: TextAlign.center,
                        style: ts(16, 500, p.textDim, height: 1.5),
                      ),
                      const Spacer(),
                    ],
                  ),
                  _Page(
                    children: [
                      const SizedBox(height: 40),
                      Text('What should we\ncall you?', style: ts(32, 800, p.text, height: 1.15)),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => canGo ? _next() : null,
                        style: ts(20, 700, p.text),
                        decoration: const InputDecoration(hintText: 'Your name'),
                      ),
                    ],
                  ),
                  _Page(
                    children: [
                      const SizedBox(height: 40),
                      Text('Your monthly\nmoney', style: ts(32, 800, p.text, height: 1.15)),
                      const SizedBox(height: 8),
                      Text(
                        'Salary after tax, or what you usually have each month. You can change it any time.',
                        style: ts(14, 500, p.textDim, height: 1.45),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _money,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,2})?'))],
                        style: ts(24, 800, p.text, tabular: true),
                        decoration: InputDecoration(
                          hintText: '0',
                          prefixText: '₹ ',
                          prefixStyle: ts(24, 800, p.accent),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text('It arrives on day', style: ts(14, 700, p.textDim)),
                      const SizedBox(height: 8),
                      DaySelector(value: _day, onChanged: (v) => setState(() => _day = v)),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: PrimaryButton(
                label: switch (_page) {
                  0 => 'Get started',
                  1 => 'Continue',
                  _ => 'Open my ledger',
                },
                icon: _page == 2 ? Icons.check_rounded : Icons.arrow_forward_rounded,
                onTap: canGo ? _next : null,
              ),
            ),
            if (_page == 0) ...[
              TextButton(
                onPressed: () => restoreFromFile(context),
                child: Text('Have a backup? Restore it', style: ts(14, 700, p.accent)),
              ),
              const Padding(padding: EdgeInsets.only(bottom: 16), child: BlackWolfSignature()),
            ],
          ],
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    );
  }
}
