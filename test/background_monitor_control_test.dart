import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fittery/src/app.dart';
import 'package:fittery/src/controller.dart';
import 'package:fittery/src/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final toggle = find.byKey(const ValueKey('background-monitor-toggle'));
  BatteryController controller() => BatteryController()
    ..ready = true
    ..onboardingCompleted = true
    ..showOnboardingOnLaunch = false
    ..reading = Reading({'level': 64, 'plugged': 0, 'status': 'Discharging'});

  testWidgets(
    'Dashboard toggle sends explicit on/off requests and follows external service changes',
    (tester) async {
      final c = controller();
      var enabled = false;
      final requests = <bool>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(BatteryController.channel, (call) async {
            if (call.method == 'monitoring') {
              enabled = call.arguments as bool;
              requests.add(enabled);
            }
            if (call.method == 'initial') {
              return {'level': 64, 'monitoring': enabled, 'plugged': 0};
            }
            if (call.method == 'history') {
              return {'points': [], 'sessions': [], 'daily': []};
            }
            return null;
          });
      await tester.pumpWidget(FitteryApp(controller: c));
      expect(find.text('64%'), findsOneWidget);
      expect(find.text('Discharging'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('LIVE')),
        findsNothing,
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(requests, [true]);
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(requests, [true, false]);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      c.monitoring = true;
      c.notifyListeners();
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      expect(requests, [true, false]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'Pending permission disables repeated taps and a rejected request keeps monitoring off',
    (tester) async {
      final c = controller();
      final permission = Completer<void>();
      var requests = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(BatteryController.channel, (call) async {
            if (call.method == 'notificationPermission') {
              return {'allowed': false, 'canRequest': true};
            }
            if (call.method == 'monitoring') {
              requests++;
              await permission.future;
            }
            return null;
          });
      await tester.pumpWidget(FitteryApp(controller: c));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pump();
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
      expect(find.text('Enabling…'), findsOneWidget);
      expect(requests, 1);
      permission.completeError(
        PlatformException(
          code: 'NOTIFICATIONS',
          message: 'Allow notifications to enable monitoring.',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open Settings'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(c.monitoring, isFalse);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNotNull);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  for (final (width, scale) in [(393.0, 1.0), (400.0, 1.3), (320.0, 2.0)]) {
    testWidgets(
      'Monitor control and fullscreen action fit at $width / $scale',
      (tester) async {
        tester.view.physicalSize = Size(width, 850);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = controller()..settings['chargingDashboard'] = true;
        await tester.pumpWidget(FitteryApp(controller: c));
        await tester.scrollUntilVisible(toggle, 160);
        await tester.pumpAndSettle();
        expect(find.text('Monitor battery'), findsOneWidget);
        expect(find.text('Fullscreen dashboard'), findsOneWidget);
        expect(find.text('Connect a charger to open.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
}
