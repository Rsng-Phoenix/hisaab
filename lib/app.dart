// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'package:flutter/material.dart';

import 'state/app_state.dart';
import 'theme/look.dart';
import 'theme/theme.dart';
import 'ui/lock_gate.dart';
import 'ui/onboarding/onboarding_screen.dart';
import 'ui/shell.dart';
import 'ui/widgets/effects.dart';
import 'ui/widgets/theme_reveal.dart';

class HisaabApp extends StatelessWidget {
  const HisaabApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          Haptics.enabled = state.look.haptics; // Appearance > Haptics
          return MaterialApp(
            title: 'Hisaab',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light, state.look),
            darkTheme: buildTheme(Brightness.dark, state.look),
            themeMode: state.themeMode,
            // Switching theme or mode fades every colour across instead of snapping.
            themeAnimationDuration: state.look.motion == MotionLevel.off || ThemeReveal.running
                ? Duration.zero
                : const Duration(milliseconds: 450),
            themeAnimationCurve: Curves.easeOutCubic,
            // App lock covers every screen (sheets and pages included).
            builder: (context, child) => ThemeReveal(child: LockGate(child: child ?? const SizedBox.shrink())),
            home: AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              switchInCurve: Curves.easeOutCubic,
              child: !state.ready
                  ? const SizedBox.shrink()
                  : state.profile.onboarded
                  ? const Shell(key: ValueKey('shell'))
                  : const OnboardingScreen(key: ValueKey('onboarding')),
            ),
          );
        },
      ),
    );
  }
}
