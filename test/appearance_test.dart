import 'package:fittery/src/app.dart';
import 'package:fittery/src/appearance.dart';
import 'package:fittery/src/controller.dart';
import 'package:fittery/src/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Theme selection updates each tab and saves the compatible setting',
    (tester) async {
      final c = BatteryController()
        ..ready = true
        ..onboardingCompleted = true
        ..showOnboardingOnLaunch = false
        ..settingsIntroAcknowledged = true
        ..backgroundAlertsOffered = true
        ..reading = Reading({'level': 54, 'status': 'Discharging'});
      final writes = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(BatteryController.channel, (
        MethodCall call,
      ) async {
        if (call.method == 'updateSetting') writes.add(call.arguments);
        return null;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(BatteryController.channel, null),
      );
      await tester.pumpWidget(FitteryApp(controller: c));
      await tester.pumpAndSettle();
      ColorScheme colors() =>
          Theme.of(tester.element(find.byType(NavigationBar))).colorScheme;
      expect(colors().surface, const Color(0xFF101311));
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      Future<void> select(String label) async {
        final themeRow = find.byKey(const ValueKey('appearance-setting'));
        await tester.scrollUntilVisible(
          themeRow,
          420,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(themeRow);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await select('Classic cyan');
      expect(writes.single, {'key': 'theme', 'value': 'Dark'});
      expect(colors().primary, const Color(0xFF35D0BD));
      for (final tab in ['History', 'Dashboard']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(colors().surface, const Color(0xFF0D1117));
      }
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await select('AMOLED Black');
      expect(colors().surface, Colors.black);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await select('System default');
      expect(colors().brightness, Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(colors().brightness, Brightness.dark);
      await select('Modern dark');
      expect(colors().primary, const Color(0xFFA8E58C));
      expect(writes.last, {'key': 'theme', 'value': 'Modern dark'});
      expect(AppAppearance.fromSetting('Dark'), AppAppearance.classic);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
}
