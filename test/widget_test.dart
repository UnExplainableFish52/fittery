import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fittery/src/app.dart';
import 'package:fittery/src/controller.dart';
import 'package:fittery/src/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(BatteryController.channel, (call) async {
          if (call.method == 'history') {
            return {'points': [], 'sessions': [], 'daily': []};
          }
          return null;
        });
  });

  test(
    'Unavailable hardware stays unavailable and dual-cell power is consistent',
    () {
      final missing = Reading({});
      expect(missing.level, isNull);
      expect(missing.power(true), isNull);
      expect(metric(null, 'mA'), '—');
      final reading = Reading({'voltageMv': 4171, 'currentMa': -545});
      expect(reading.power(false), closeTo(-2.273195, 0.000001));
      expect(reading.power(true), closeTo(-4.54639, 0.000001));
    },
  );

  testWidgets('Dashboard charge gauge follows live readings and alerts', (
    tester,
  ) async {
    final controller = BatteryController()
      ..ready = true
      ..onboardingCompleted = true
      ..settingsIntroAcknowledged = true
      ..backgroundAlertsOffered = true
      ..showOnboardingOnLaunch = false;
    await tester.pumpWidget(FitteryApp(controller: controller));
    await tester.pumpAndSettle();

    final gauge = find.byKey(const ValueKey('dashboard-charge-gauge'));
    final scheme = Theme.of(tester.element(gauge)).colorScheme;
    expect(tester.widget<LinearProgressIndicator>(gauge).value, 0);
    expect(find.text('Connecting…'), findsOneWidget);

    for (final (level, status, alerts, color) in [
      (0, 'Discharging', 0, scheme.onSurfaceVariant),
      (12, 'Discharging', 2, scheme.tertiary),
      (14, 'Charging', 6, scheme.error),
      (52, 'Charging', 0, scheme.primary),
      (100, 'Full', 0, scheme.onSurfaceVariant),
    ]) {
      controller.reading = Reading({
        'level': level,
        'status': status,
        'activeAlertMask': alerts,
      });
      controller.notifyListeners();
      await tester.pump();

      final bar = tester.widget<LinearProgressIndicator>(gauge);
      expect(bar.value, level / 100);
      expect(bar.color, color);
      expect(tester.widget<Text>(find.text('$level%')).style?.color, color);
    }

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final (size, textScale) in [
    (const Size(400, 850), 1.0),
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 1.5),
  ]) {
    testWidgets(
      'Three tabs and readable telemetry at $size, text scale $textScale',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final controller = BatteryController()
          ..ready = true
          ..reading = Reading({
            'level': 84,
            'status': 'Charging',
            'plugged': 1,
            'voltageMv': 4150,
            'currentMa': 2350,
            'temperatureC': 32.0,
            'health': 'Good',
            'source': 'AC charger',
            'model': 'Phone',
            'manufacturer': 'Manufacturer',
          });
        await tester.pumpWidget(
          FitteryApp(
            controller: controller
              ..ready = true
              ..onboardingCompleted = true
              ..settingsIntroAcknowledged = true
              ..backgroundAlertsOffered = true
              ..showOnboardingOnLaunch = false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('84%'), findsOneWidget);
        if (size.width == 400 && textScale == 1) {
          for (final value in [
            '4.15 V',
            '+2350 mA',
            '+9.75 W',
            '32.0 °C',
            'Monitor battery',
          ]) {
            expect(find.text(value).hitTestable(), findsOneWidget);
          }
        }
        if (size.width == 320) {
          expect(
            tester.getTopLeft(find.text('Current')).dy,
            greaterThan(tester.getTopLeft(find.text('Voltage')).dy),
          );
        }
        expect(find.byType(NavigationDestination), findsNWidgets(3));
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('metric-voltageMv')),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('4.15 V'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('No recordings yet'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('No recordings yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(find.text('Alert sounds'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      },
    );
  }

  testWidgets('Clear history requires explicit confirmation', (tester) async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(BatteryController.channel, (call) async {
          calls.add(call.method);
          return call.method == 'history'
              ? {'points': [], 'sessions': [], 'daily': []}
              : null;
        });
    final controller = BatteryController()..ready = true;
    await tester.pumpWidget(
      FitteryApp(
        controller: controller
          ..ready = true
          ..onboardingCompleted = true
          ..settingsIntroAcknowledged = true
          ..backgroundAlertsOffered = true
          ..showOnboardingOnLaunch = false,
      ),
    );
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Clear all recordings'),
      450,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all recordings'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('clearHistory')));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('clearHistory')));
    await tester.tap(find.text('Clear all recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear history'));
    await tester.pumpAndSettle();
    expect(calls, contains('clearHistory'));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
