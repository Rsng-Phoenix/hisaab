import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/ui/settings/settings_screen.dart';

void main() {
  test('the version shown in the app matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    final pub = line.split(':')[1].trim().split('+').first;
    expect(appVersion, pub);
  });
}
