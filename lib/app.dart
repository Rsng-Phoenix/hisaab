// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import 'state/app_state.dart';
import 'theme/theme.dart';
import 'ui/onboarding/onboarding_screen.dart';
import 'ui/shell.dart';

class HisaabApp extends StatelessWidget {
  const HisaabApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'Hisaab',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: state.themeMode,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            switchInCurve: Curves.easeOutCubic,
            child: !state.ready
                ? const SizedBox.shrink()
                : state.profile.onboarded
                ? const Shell(key: ValueKey('shell'))
                : const OnboardingScreen(key: ValueKey('onboarding')),
          ),
        ),
      ),
    );
  }
}
