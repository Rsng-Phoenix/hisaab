// Hisaab - personal money ledger. (c) 2026 BlackWolf.
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../theme/theme.dart';
import 'settings/security_page.dart' show unlockNow;
import 'widgets/brand.dart';
import 'widgets/common.dart';

/// Covers the whole app with a blurred lock screen when app lock is on: at start, and when you come
/// back after the chosen delay. Unlock with fingerprint / face / screen lock.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _asking = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = AppScope.read(context);
      if (s.lockOn) {
        setState(() => _locked = true);
        _unlock();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_asking) return; // the fingerprint prompt itself pauses the app
    final s = AppScope.read(context);
    if (!s.lockOn) return;
    if (state == AppLifecycleState.paused) {
      _leftAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _leftAt != null) {
      final away = DateTime.now().difference(_leftAt!).inSeconds;
      _leftAt = null;
      if (away >= s.lockAfterSeconds) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    final ok = await unlockNow('Unlock Hisaab');
    _asking = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Stack(
      children: [
        widget.child,
        IgnorePointer(
          ignoring: !_locked,
          child: AnimatedOpacity(
            opacity: _locked ? 1 : 0,
            duration: context.motion(260),
            child: !_locked
                ? const SizedBox.expand()
                : BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      color: p.bg.withValues(alpha: .86),
                      alignment: Alignment.center,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const HisaabLogo(size: 84),
                            const SizedBox(height: 18),
                            Text('Hisaab is locked', style: ts(19, 800, p.text)),
                            const SizedBox(height: 22),
                            Pressable(
                              onTap: _unlock,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                                decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(18)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.fingerprint_rounded, color: p.onAccent),
                                    const SizedBox(width: 8),
                                    Text('Unlock', style: ts(16, 750, p.onAccent)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
