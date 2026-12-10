import 'decision_dialog.dart';
import 'notification_permission.dart';
import 'notification_elements.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';
import 'controller.dart';
import 'appearance.dart';
import 'models.dart';
import 'threshold_control.dart';
import 'about_section.dart';
import 'current_chart.dart';
import 'onboarding.dart';
import 'charging_dashboard.dart';

part 'monitor_history.dart';
part 'saved_metric_graph.dart';
part 'metric_chart.dart';

class _ModalObserver extends NavigatorObserver {
  final VoidCallback onChanged;
  _ModalObserver(this.onChanged);
  int modals = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) modals++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) modals--;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChanged());
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) modals--;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChanged());
  }
}

class FitteryApp extends StatefulWidget {
  const FitteryApp({super.key, this.controller});
  final BatteryController? controller;
  @override
  State<FitteryApp> createState() => _FitteryAppState();
}

class _FitteryAppState extends State<FitteryApp> with WidgetsBindingObserver {
  late final BatteryController controller;
  int index = 0;
  bool _animateTab = false;
  final _navigator = GlobalKey<NavigatorState>();
  bool _showingSessionPrompt = false, _showingSettingsIntro = false;
  bool _launchResolved = false, _showWelcome = false;
  late final _modalObserver = _ModalObserver(_checkAlerts);
  DialogRoute<void>? _alertRoute;
  int _dialogAlertBit = 0;
  bool _showingAlert = false;
  int _shownAlertMask = 0;

  void _dismissAlertRoute() {
    final route = _alertRoute;
    _alertRoute = null;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  void _checkAlerts() {
    final mask = controller.reading?.number('activeAlertMask')?.toInt() ?? 0;
    _shownAlertMask &= mask;
    final pending = mask & ~_shownAlertMask;
    if (!mounted ||
        !controller.appActive ||
        _showWelcome ||
        controller.onboardingVisible ||
        _showingAlert ||
        _showingSessionPrompt ||
        _showingSettingsIntro ||
        permissionDialogOpen ||
        _modalObserver.modals > 0 ||
        pending == 0) {
      return;
    }
    _showingAlert = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final ctx = _navigator.currentContext;
        if (!mounted ||
            ctx == null ||
            !ctx.mounted ||
            !controller.appActive ||
            _modalObserver.modals > 0) {
          return;
        }
        final current =
            (controller.reading?.number('activeAlertMask')?.toInt() ?? 0) &
            ~_shownAlertMask;
        if (current == 0) return;
        final bit = current & 4 != 0
            ? 4
            : current & 1 != 0
            ? 1
            : 2;
        _dialogAlertBit = bit;
        _shownAlertMask |= bit;
        final minutes = controller.settings['heatReminderMinutes'] ?? 5;
        final title = switch (bit) {
          4 => 'Battery temperature is high',
          1 => 'Charging target reached',
          _ => 'Battery is running low',
        };
        final message = switch (bit) {
          4 =>
            'Battery temperature is ${controller.reading?.number('temperatureC')}°C. Your alert threshold is ${controller.settings['heatLimit']}°C. Let your phone cool down.',
          1 =>
            'Battery is at ${controller.reading?.number('level')}%. Your charging target is ${controller.settings['chargeLimit']}%. You can unplug your charger.',
          _ =>
            'Battery is at ${controller.reading?.number('level')}%. Your low-battery limit is ${controller.settings['lowLimit']}%. Connect a charger soon.',
        };
        var acknowledging = false;
        final route = DialogRoute<void>(
          context: ctx,
          barrierDismissible: false,
          builder: (dialogContext) => StatefulBuilder(
            builder: (dialogContext, updateDialog) => PopScope(
              canPop: false,
              child: AlertDialog(
                title: Text(title),
                content: Text(message),
                actions: [
                  FilledButton(
                    onPressed: acknowledging
                        ? null
                        : () async {
                            if (acknowledging) return;
                            updateDialog(() => acknowledging = true);
                            await runAction(dialogContext, () async {
                              await BatteryController.channel
                                  .invokeMethod<void>('acknowledgeAlert', bit);
                              // A native event may already have removed this exact dialog.
                              // Never pop the navigator: that could remove the user's page.
                              _dismissAlertRoute();
                              await controller.loadInitial();
                            });
                            if (dialogContext.mounted) {
                              updateDialog(() => acknowledging = false);
                            }
                          },
                    child: Text(
                      bit == 4 ? 'Silence for $minutes Minutes' : 'Silence',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        _alertRoute = route;
        await _navigator.currentState!.push(route);
      } finally {
        _alertRoute = null;
        _dialogAlertBit = 0;
        _showingAlert = false;
        if (mounted) {
          _checkAlerts();
          _checkSessionPrompt();
          _checkSettingsIntro();
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void initState() {
    super.initState();
    controller = widget.controller ?? BatteryController();
    controller.addListener(_controllerChanged);
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller == null) unawaited(controller.initialize());
    _resolveLaunch();
    _checkAlerts();
    _checkSessionPrompt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_controllerChanged);
    if (widget.controller == null) controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    controller.setAppActive(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      unawaited(controller.loadInitial());
      _checkAlerts();
      _checkSessionPrompt();
      _checkSettingsIntro();
    }
  }

  void _checkSessionPrompt() {
    if (!mounted ||
        !_launchResolved ||
        _showWelcome ||
        controller.onboardingVisible ||
        controller.chargingDashboardVisible ||
        _showingSessionPrompt ||
        _showingSettingsIntro ||
        _showingAlert ||
        !controller.appActive ||
        controller.sessionPrompt == null) {
      return;
    }
    _showingSessionPrompt = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final prompt = controller.sessionPrompt;
        final context = _navigator.currentContext;
        if (!mounted ||
            context == null ||
            prompt == null ||
            !controller.appActive) {
          return;
        }
        await controller.dismissSessionPrompt(prompt['token'] as num);
        if (!context.mounted) return;
        final enable = prompt['kind'] == 'enableMonitor';
        if (enable &&
            (controller.monitoring ||
                controller.reading?.number('plugged') == 0)) {
          return;
        }
        final open =
            prompt['kind'] == 'openReport' ||
            await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => DecisionDialog(
                    title: Text(
                      enable
                          ? 'Record this charging session?'
                          : 'Your charging report is ready',
                    ),
                    content: Text(
                      enable
                          ? 'Monitor mode is off. Enable it to save readings and graphs from now until you stop monitoring.'
                          : 'Your charger is disconnected and your readings are saved. View the charging graphs in your monitor recording. Monitor mode stays on.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Later'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: Text(
                          enable ? 'Enable monitor mode' : 'View report',
                        ),
                      ),
                    ],
                  ),
                ) ==
                true;
        if (!mounted || !context.mounted || !open) return;
        if (enable) {
          if (controller.monitoring ||
              controller.reading?.number('plugged') == 0) {
            return;
          }
          await runAction(context, () => controller.setMonitoring(true));
        } else {
          unawaited(
            _navigator.currentState!.push(
              MaterialPageRoute<void>(
                builder: (_) => MonitorRecordingPage(
                  c: controller,
                  id: (prompt['recordingId'] as num).toInt(),
                  chargingSince: (prompt['startTime'] as num).toInt(),
                  chargingUntil: (prompt['endTime'] as num).toInt(),
                ),
              ),
            ),
          );
        }
      } catch (e) {
        final context = _navigator.currentContext;
        if (context != null && context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text(
                'Could not open the charging prompt. Try again from History.',
              ),
            ),
          );
        }
      } finally {
        _showingSessionPrompt = false;
        if (mounted) {
          _checkSessionPrompt();
          _checkSettingsIntro();
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _checkSettingsIntro() {
    if (!mounted ||
        index != 2 ||
        !controller.ready ||
        _showWelcome ||
        !controller.appActive ||
        _showingSessionPrompt ||
        _showingAlert ||
        _showingSettingsIntro ||
        controller.onboardingVisible ||
        controller.chargingDashboardVisible ||
        (controller.settingsIntroAcknowledged &&
            controller.backgroundAlertsOffered)) {
      return;
    }
    _showingSettingsIntro = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final context = _navigator.currentContext;
      try {
        if (!mounted || context == null || !context.mounted || index != 2) {
          return;
        }
        if (_navigator.currentState?.canPop() == true) return;
        if (!controller.settingsIntroAcknowledged) {
          final accepted = await showDialog<bool>(
            context: context,
            builder: (ctx) => DecisionDialog(
              title: const Text('Make Fittery yours'),
              content: const Text(
                'Your configured battery alerts can run with Background Alerts.\n\n'
                'For detailed live readings and saved history, turn on the Monitor battery toggle in Settings. It updates the live notification and records battery changes more frequently. Turn it off whenever you only need alerts; Background Alerts stays independent.\n\n'
                '• Charging Dashboard and lock-screen options\n'
                '• Battery-level and temperature alerts\n'
                '• Custom alarm thresholds and sounds\n'
                '• Background Alerts without recording\n'
                '• Optional live monitoring and notification refresh intervals\n'
                '• Charging history, graphs, and display preferences',
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Explore Settings'),
                ),
              ],
            ),
          );
          if (accepted != true) return;
          await controller.acknowledgeRelease('settingsIntroAcknowledged');
        }
        if (!mounted ||
            !context.mounted ||
            index != 2 ||
            !controller.appActive ||
            controller.backgroundAlertsOffered) {
          return;
        }
        if (controller.backgroundAlertsEnabled) {
          await controller.acknowledgeRelease('backgroundAlertsOffered');
          return;
        }
        final enable = await showDialog<bool>(
          context: context,
          builder: (ctx) => DecisionDialog(
            title: const Text('Alerts, even when Fittery is closed'),
            content: const Text(
              'Background Alerts watches battery level and temperature using Android battery updates. It uses your existing thresholds and sounds without recording statistics or enabling Monitor Mode. A quiet status notification stays available; Android may delay updates or restrict background activity.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Not Now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Enable Background Alerts'),
              ),
            ],
          ),
        );
        if (enable == null) return;
        if (enable && context.mounted) {
          await enableBackgroundAlertsWithPermission(context, controller);
        }
        await controller.acknowledgeRelease('backgroundAlertsOffered');
      } catch (e) {
        if (context != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Your preference could not be saved. Try again in Settings.',
              ),
            ),
          );
        }
      } finally {
        _showingSettingsIntro = false;
      }
    });
  }

  bool _resolveLaunch() {
    if (_launchResolved || !controller.ready) return false;
    _launchResolved = true;
    _showWelcome = controller.shouldShowOnboarding;
    controller.setDashboardVisible(!_showWelcome);
    return true;
  }

  void _controllerChanged() {
    if (_resolveLaunch() && mounted) setState(() {});
    final mask = controller.reading?.number('activeAlertMask')?.toInt() ?? 0;
    if (_alertRoute != null && mask & _dialogAlertBit == 0) {
      _dismissAlertRoute();
    }
    _checkAlerts();
    _checkSessionPrompt();
    _checkSettingsIntro();
  }

  void _finishWelcome() {
    setState(() => _showWelcome = false);
    controller.setDashboardVisible(index == 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkSessionPrompt();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final appearance = AppAppearance.fromSetting(
        controller.settings['theme'],
      );
      return MaterialApp(
        restorationScopeId: 'fittery',
        navigatorKey: _navigator,
        navigatorObservers: [_modalObserver],
        title: 'Fittery',
        debugShowCheckedModeBanner: false,
        theme: appearance.light,
        darkTheme: appearance.dark,
        themeMode: appearance.mode,
        home: !_launchResolved
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : _showWelcome
            ? OnboardingPage(c: controller, onFinished: _finishWelcome)
            : Builder(
                builder: (context) => Scaffold(
                  appBar: AppBar(
                    titleSpacing: 16,
                    title: Row(
                      children: [
                        if (index == 0) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: Image.asset(
                              'store-assets/app-icon-512.png',
                              width: 28,
                              height: 28,
                              excludeFromSemantics: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            ['Fittery', 'History', 'Settings'][index],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  body: SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Column(
                          children: [
                            if (controller.error != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  4,
                                  24,
                                  8,
                                ),
                                child: Text(
                                  controller.error!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: TweenAnimationBuilder<double>(
                                key: ValueKey('tab-transition-$index'),
                                tween: Tween(
                                  begin: _animateTab ? 0 : 1,
                                  end: 1,
                                ),
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                builder: (context, progress, child) =>
                                    Transform.translate(
                                      offset: Offset(0, 6 * (1 - progress)),
                                      child: Opacity(
                                        opacity: .75 + .25 * progress,
                                        child: child,
                                      ),
                                    ),
                                child: switch (index) {
                                  0 => DashboardPage(c: controller),
                                  1 => HistoryPage(c: controller),
                                  _ => SettingsPage(c: controller),
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  bottomNavigationBar: NavigationBar(
                    height: 72,
                    animationDuration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    selectedIndex: index,
                    onDestinationSelected: (value) {
                      if (index == value) return;
                      setState(() {
                        index = value;
                        _animateTab = true;
                      });
                      controller.setDashboardVisible(value == 0);
                      controller.setHistoryVisible(value == 1);
                      _checkSettingsIntro();
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard_rounded),
                        label: 'Dashboard',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.show_chart_rounded),
                        label: 'History',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings),
                        label: 'Settings',
                      ),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}

Future<void> runAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) {
      if (e is PlatformException && e.code == 'NOTIFICATIONS') {
        final controller = context
            .findAncestorStateOfType<_FitteryAppState>()
            ?.controller;
        if (controller != null) {
          await ensureNotificationPermission(context, controller);
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is PlatformException
                ? e.message ?? 'Could not complete action.'
                : 'Could not complete action: $e',
          ),
        ),
      );
    }
  }
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 14),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

const graphMetrics = <String, String>{
  'voltageMv': 'Voltage',
  'currentMa': 'Current',
  'powerW': 'Power',
  'temperatureC': 'Temperature',
};

Color _metricColor(ColorScheme scheme, String key) => switch (key) {
  'voltageMv' => scheme.tertiary,
  'powerW' => scheme.secondary,
  _ => scheme.primary,
};

String chargingAlarmStatus(BatteryController c) {
  if (!c.flag('chargeAlert')) return 'Alarm off · turn on to notify';
  if (!c.notificationsAllowed) {
    return 'Alarm on · notification permission needed';
  }
  final r = c.reading;
  if (r?.plugged != true) return 'Alarm on · waiting for a power connection';
  final level = r?.level;
  final limit = (c.settings['chargeLimit'] as num).toInt();
  if (level != null && level >= limit) {
    if (r?.data['alarmActive'] == true) {
      return c.flag('sound')
          ? 'Target reached · alert active'
          : 'Target reached · alarm sound is off';
    }
    if (r?.data['chargeAlertLatched'] == true) {
      return 'Target acknowledged · select a target again to re-arm';
    }
    return 'Target reached · checking alert';
  }
  return 'Alarm on · current ${level ?? '—'}%, target $limit%';
}

class _ChargeHeader extends StatelessWidget {
  const _ChargeHeader({required this.c});
  final BatteryController c;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reading = c.reading;
    final level = reading?.level;
    final status = reading?.text('status') ?? 'Connecting…';
    final alerts = reading?.number('activeAlertMask')?.toInt() ?? 0;
    final (warning, color) = switch (alerts) {
      _ when alerts & 4 != 0 => ('High temperature', scheme.error),
      _ when alerts & 2 != 0 => ('Low battery', scheme.tertiary),
      _ => (
        '',
        reading?.charging == true ? scheme.primary : scheme.onSurfaceVariant,
      ),
    };
    final header = Semantics(
      label: level == null
          ? 'Battery percentage unavailable'
          : 'Battery $level percent',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              level == null ? '—' : '$level%',
              style: TextStyle(
                color: level == null ? scheme.onSurfaceVariant : color,
                fontSize: 56,
                height: 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: -1.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            warning.isEmpty ? status : '$status · $warning',
            style: TextStyle(fontSize: 16, color: color),
          ),
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              key: const ValueKey('dashboard-charge-gauge'),
              value: (level ?? 0).clamp(0, 100) / 100,
              minHeight: 12,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: scheme.surfaceContainerHighest,
              color: color,
              stopIndicatorRadius: 0,
              trackGap: 0,
            ),
          ),
        ],
      ),
    );
    if (!c.flag('chargingDashboard')) return header;
    final plugged = reading?.plugged == true;
    return Tooltip(
      message: plugged
          ? 'Open charging dashboard'
          : 'Connect a charger to open dashboard',
      child: InkWell(
        key: const ValueKey('battery-charging-dashboard-shortcut'),
        onTap: plugged && !c.chargingDashboardVisible
            ? () => showChargingDashboard(context, c)
            : null,
        child: header,
      ),
    );
  }
}

class BackgroundMonitorControl extends StatefulWidget {
  const BackgroundMonitorControl({super.key, required this.c});
  final BatteryController c;
  @override
  State<BackgroundMonitorControl> createState() =>
      _BackgroundMonitorControlState();
}

class _BackgroundMonitorControlState extends State<BackgroundMonitorControl> {
  bool? _requested;

  Future<void> _change(bool enabled) async {
    if (_requested != null || enabled == widget.c.monitoring) return;
    setState(() => _requested = enabled);
    try {
      await runAction(context, () => widget.c.setMonitoring(enabled));
    } finally {
      if (mounted) setState(() => _requested = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final on = widget.c.monitoring;
      final available = widget.c.reading != null || on;
      return SwitchListTile.adaptive(
        key: const ValueKey('background-monitor-toggle'),
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'Monitor battery',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        dense: true,
        subtitle: switch (_requested) {
          true => const Text('Enabling…'),
          false => const Text('Stopping…'),
          null => available ? null : const Text('Waiting for battery readings'),
        },
        value: on,
        onChanged: available && _requested == null ? _change : null,
      );
    },
  );
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.c});
  final BatteryController c;
  @override
  Widget build(BuildContext context) {
    final r = c.reading;
    final dual = c.flag('dualCell');
    final power = r?.power(dual);
    final full = r?.text('status') == 'Full';
    final temp = r?.number('temperatureC');
    final voltage = r?.voltage(dual);
    final capacity = r?.number('fullCapacityMah');
    final design = r?.number('designCapacityMah');
    final health = r?.number('healthPercent');
    final millivolts = c.flag('millivolts');
    final fahrenheit = c.flag('fahrenheit');
    final values = {
      'voltageMv': metric(
        millivolts
            ? voltage
            : voltage == null
            ? null
            : voltage / 1000,
        millivolts ? 'mV' : 'V',
        decimals: millivolts ? 0 : 2,
      ),
      'currentMa': metric(r?.current, 'mA', signed: true),
      'powerW': metric(power, 'W', decimals: 2, signed: true),
      'temperatureC': metric(
        temp == null
            ? null
            : fahrenheit
            ? temp * 1.8 + 32
            : temp,
        fahrenheit ? '°F' : '°C',
        decimals: 1,
      ),
    };
    final eta = r?.number('remainingMs');
    final etaLabel = r?.plugged == true ? 'Time to full' : 'Est. battery life';
    final etaValue = full
        ? 'Full'
        : eta == null
        ? '—'
        : durationLabel(eta);
    return RefreshIndicator(
      onRefresh: c.refreshReading,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _ChargeHeader(c: c),
          const SectionLabel('Live readings'),
          _LiveReadings(c: c, values: values, estimate: (etaLabel, etaValue)),
          const SizedBox(height: 8),
          BackgroundMonitorControl(c: c),
          if (c.flag('chargingDashboard'))
            ChargingDashboardEntry(c: c, compact: true),
          const SectionLabel('Battery details'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            key: const ValueKey('battery-health-details'),
            dense: true,
            title: infoRow(
              context,
              'Health',
              health == null ? r?.text('health') ?? '—' : '≈${health.round()}%',
            ),

            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => DecisionDialog(
                title: const Text('About battery health'),
                content: SingleChildScrollView(
                  child: Text(
                    'Android health status: ${r?.text('health') ?? 'Unavailable'}.\n\n'
                    'A percentage is shown only when the same battery controller exposes both full and design capacities. It is a firmware capacity estimate, not an independent measurement of degradation.\n\n'
                    'Remaining charge and a single partial charging session cannot reliably establish battery health. A low cycle count alone cannot validate a capacity estimate. Some phones expose incomplete or inconsistent battery data.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ),
          infoRow(context, 'Power source', r?.text('source') ?? '—'),
          infoRow(
            context,
            capacity == null && design != null ? 'Design capacity' : 'Capacity',
            capacity == null && design == null
                ? 'Unavailable'
                : metric(capacity ?? design, 'mAh'),
          ),
          if (capacity != null && design != null)
            infoRow(context, 'Design capacity', metric(design, 'mAh')),
          infoRow(
            context,
            'Charge cycles',
            r?.number('cycles')?.toStringAsFixed(0) ?? 'Unavailable',
          ),
          ListenableBuilder(
            listenable: c.networkChanges,
            builder: (context, _) => DashboardNetwork(c: c),
          ),
          ListenableBuilder(
            listenable: c.networkChanges,
            builder: (context, _) => DashboardMiscellaneous(c: c),
          ),
        ],
      ),
    );
  }
}

class _LiveReadings extends StatelessWidget {
  const _LiveReadings({
    required this.c,
    required this.values,
    required this.estimate,
  });
  final (String, String) estimate;
  final BatteryController c;
  final Map<String, String> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns =
                  constraints.maxWidth >=
                  16 * MediaQuery.textScalerOf(context).scale(20);
              final width = twoColumns
                  ? constraints.maxWidth / 2
                  : constraints.maxWidth;
              return Wrap(
                children: [
                  for (final metric in graphMetrics.entries)
                    SizedBox(
                      width: width,
                      child: Semantics(
                        button: true,
                        hint: 'View graph',
                        child: InkWell(
                          key: ValueKey('metric-${metric.key}'),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => TelemetryPage(
                                c: c,
                                initialMetric: metric.key,
                              ),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  metric.value,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  values[metric.key]!,
                                  style: TextStyle(
                                    color: values[metric.key] == '—'
                                        ? scheme.onSurfaceVariant
                                        : _metricColor(scheme, metric.key),
                                    fontSize: 20,
                                    fontWeight: FontWeight.w500,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
            child: infoRow(context, estimate.$1, estimate.$2),
          ),
        ],
      ),
    );
  }
}

class DashboardNetwork extends StatelessWidget {
  const DashboardNetwork({super.key, required this.c});
  final BatteryController c;

  @override
  Widget build(BuildContext context) {
    final enabled = c.flag('networkEnabled');
    final connection =
        c.network?.text('connectionType', 'Connecting') ?? 'Connecting';
    final status = c.network?.number('downloadBytesPerSecond') == null
        ? 'Waiting for next sample'
        : connection;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          'Network activity',
          trailing: Semantics(
            label: 'Enable dashboard network activity',
            child: Switch.adaptive(
              key: const ValueKey('network-enabled'),
              value: enabled,
              onChanged: c.reading == null
                  ? null
                  : (value) => runAction(
                      context,
                      () => c.save('networkEnabled', value),
                    ),
            ),
          ),
        ),
        if (enabled) ...[
          infoRow(
            context,
            'Download',
            networkRate(c.network?.number('downloadBytesPerSecond')),
          ),
          infoRow(
            context,
            'Upload',
            networkRate(c.network?.number('uploadBytesPerSecond')),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          enabled
              ? c.networkError ??
                    '$status · Device-wide traffic refreshes every second while Dashboard is open.'
              : 'Turn on to see live traffic while Dashboard is open.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class DashboardMiscellaneous extends StatelessWidget {
  const DashboardMiscellaneous({super.key, required this.c});
  final BatteryController c;

  @override
  Widget build(BuildContext context) {
    final device = c.deviceInfo;
    final network = c.network;
    final enabled = c.flag('networkEnabled');
    final connected = network?.data['connected'] == true;
    String text(String key) => device?.text(key) ?? 'Unavailable';
    Widget group(String title, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [SectionLabel(title), ...rows],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group('Network information', [
          infoRow(
            context,
            'Default connection',
            !enabled
                ? 'Monitoring off'
                : network?.text('connectionType') ?? 'Connecting',
          ),
          if (enabled && network != null) ...[
            infoRow(
              context,
              'Internet access',
              !connected
                  ? 'Disconnected'
                  : network.data['internetValidated'] == true
                  ? 'Validated by Android'
                  : 'Not validated',
            ),
            if (connected)
              infoRow(
                context,
                'Data usage',
                network.data['metered'] == true
                    ? 'Metered connection'
                    : 'Unmetered connection',
              ),
            if (network.data['wifi'] == true) ...[
              infoRow(
                context,
                'Wi-Fi name',
                network.text('accessPoint', 'Hidden by Android'),
              ),
              infoRow(context, 'Wi-Fi band', network.text('wifiBand')),
              infoRow(
                context,
                'Frequency',
                network.number('frequencyMhz') == null
                    ? 'Unavailable'
                    : metric(network.number('frequencyMhz'), 'MHz'),
              ),
              infoRow(
                context,
                'Wi-Fi link rate',
                network.number('linkSpeedMbps') == null
                    ? 'Unavailable'
                    : metric(network.number('linkSpeedMbps'), 'Mbps'),
              ),
              Text(
                'Android may hide the Wi-Fi name. Link rate is the Wi-Fi connection rate, not measured internet speed.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            infoRow(
              context,
              'Combined traffic',
              networkRate(network.number('combinedBytesPerSecond')),
            ),
          ],
        ]),
        const SizedBox(height: 12),
        group('Device information', [
          infoRow(
            context,
            'Device',
            device?.text('model') ?? c.reading?.text('model') ?? 'Unavailable',
          ),
          infoRow(
            context,
            'Manufacturer',
            device?.text('manufacturer') ??
                c.reading?.text('manufacturer') ??
                'Unavailable',
          ),
          infoRow(
            context,
            'Android',
            device == null
                ? 'Unavailable'
                : '${text('androidVersion')} · API ${text('apiLevel')}',
          ),
          infoRow(context, 'Security patch', text('securityPatch')),
          infoRow(context, 'SoC model', text('socModel')),
          infoRow(context, 'SoC manufacturer', text('socManufacturer')),
          infoRow(context, 'CPU architectures', text('architectures')),
          infoRow(context, 'Available CPU cores', text('availableProcessors')),
          infoRow(
            context,
            'Usable RAM',
            memorySize(device?.number('totalRamBytes')),
          ),
          if (device?.number('advertisedRamBytes') != null)
            infoRow(
              context,
              'Advertised RAM',
              memorySize(device?.number('advertisedRamBytes')),
            ),
          infoRow(
            context,
            'Data partition size',
            memorySize(device?.number('dataTotalBytes')),
          ),
          infoRow(
            context,
            'Data partition available',
            memorySize(device?.number('dataAvailableBytes')),
          ),
          infoRow(
            context,
            'Display mode',
            device?.number('displayWidth') == null
                ? 'Unavailable'
                : '${text('displayWidth')} × ${text('displayHeight')} · ${metric(device?.number('displayRefreshRate'), 'Hz')}',
          ),
          infoRow(
            context,
            'Board',
            device?.text('board') ?? c.reading?.text('board') ?? 'Unavailable',
          ),
          infoRow(
            context,
            'Battery technology',
            c.reading?.text('technology') ?? 'Unavailable',
          ),
          if (c.deviceInfoError != null)
            Text(c.deviceInfoError!, style: const TextStyle(fontSize: 11)),
        ]),
      ],
    );
  }
}

Widget infoRow(BuildContext context, String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 2,
        child: Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
          ),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        flex: 3,
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 14),
        ),
      ),
    ],
  ),
);

class TelemetryPage extends StatefulWidget {
  const TelemetryPage({
    super.key,
    required this.c,
    required this.initialMetric,
  });
  final BatteryController c;
  final String initialMetric;
  @override
  State<TelemetryPage> createState() => _TelemetryPageState();
}

class _TelemetryPageState extends State<TelemetryPage> {
  late final Set<String> selected = {widget.initialMetric};
  int _revision = 0;
  void _visibility() => widget.c.setTelemetryVisible(
    true,
    needsHistory: selected.any((key) => key != 'currentMa'),
    historySeconds:
        selected.any((key) => key != 'currentMa' && key != 'temperatureC')
        ? 5
        : 60,
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _visibility();
    });
  }

  @override
  void dispose() {
    widget.c.setTelemetryVisible(false);
    super.dispose();
  }

  Future<void> _refresh() async {
    await widget.c.refreshHistory();
    if (mounted) setState(() => _revision++);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Scaffold(
      appBar: AppBar(title: const Text('Telemetry')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Choose the readings to compare',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    selected.length == 1 && selected.contains('currentMa')
                        ? 'Live current · choose a range below'
                        : 'Other metrics: last hour · current has its own range',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: graphMetrics.entries
                        .map(
                          (metric) => FilterChip(
                            key: ValueKey('graph-toggle-${metric.key}'),
                            label: Text(metric.value),
                            selected: selected.contains(metric.key),
                            onSelected: (on) {
                              setState(() {
                                if (on) {
                                  selected.add(metric.key);
                                } else {
                                  selected.remove(metric.key);
                                }
                              });
                              _visibility();
                            },
                          ),
                        )
                        .toList(),
                  ),
                  if (selected.any((key) => key != 'currentMa'))
                    ListenableBuilder(
                      listenable: c.historyChanges,
                      builder: (_, _) => Column(
                        children: [
                          if (!c.historyLoaded && c.historyLoading)
                            const LinearProgressIndicator(minHeight: 2),
                          if (c.historyError != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                c.historyError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (selected.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Text(
                        'Select a metric to display its recorded graph.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ...graphMetrics.entries
                      .where((e) => selected.contains(e.key))
                      .map((metric) {
                        if (metric.key == 'currentMa') {
                          return Padding(
                            key: const ValueKey('graph-panel-currentMa'),
                            padding: const EdgeInsets.only(top: 18),
                            child: Panel(child: CurrentChart(c: c)),
                          );
                        }
                        final color = _metricColor(
                          Theme.of(context).colorScheme,
                          metric.key,
                        );
                        final (label, transform) = switch (metric.key) {
                          'temperatureC' => (
                            c.flag('fahrenheit')
                                ? 'Temperature · °F'
                                : 'Temperature · °C',
                            (double v) =>
                                c.flag('fahrenheit') ? v * 1.8 + 32 : v,
                          ),
                          'powerW' => (
                            'Net power · W',
                            (double v) => v * (c.flag('dualCell') ? 2 : 1),
                          ),
                          'voltageMv' => (
                            c.flag('millivolts')
                                ? 'Voltage · mV'
                                : 'Voltage · V',
                            (double v) =>
                                v *
                                (c.flag('dualCell') ? 2 : 1) /
                                (c.flag('millivolts') ? 1 : 1000),
                          ),
                          _ => throw StateError('Unknown telemetry metric'),
                        };
                        return Padding(
                          key: ValueKey('graph-panel-${metric.key}'),
                          padding: const EdgeInsets.only(top: 18),
                          child: Panel(
                            child: SavedMetricGraph(
                              source: c.historyPoints,
                              initialPoints: c.points,
                              metric: metric.key,
                              label: label,
                              color: color,
                              transform: transform,
                              active: () => c.appActive,
                              recentHour: true,
                              viewKey:
                                  '$_revision/${c.flag('fahrenheit')}/${c.flag('dualCell')}/${c.flag('millivolts')}',
                            ),
                          ),
                        );
                      }),
                  if (selected.any((key) => key != 'currentMa'))
                    const Padding(
                      padding: EdgeInsets.only(top: 20),
                      child: Text(
                        'Saved readings from the last hour. Gaps and unsupported readings stay blank.',
                        style: TextStyle(fontSize: 11, height: 1.6),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String clockLabel(num millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis.toInt());
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}';
}

Widget telemetryGraph(
  BuildContext context,
  List<Map<String, dynamic>> points,
  String key,
  String label,
  Color color,
  double Function(double) transform,
) => MetricChart(
  points: points,
  metric: key,
  label: label,
  color: color,
  transform: transform,
);

String timeLabel(num millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis.toInt());
  return '${d.day}/${d.month} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

Widget sessionCard(
  BuildContext context,
  Map<String, dynamic> s, {
  bool dualCell = false,
}) {
  final charging = s['kind'] == 'Charging';
  final active = s['active'] == true;
  final scheme = Theme.of(context).colorScheme;
  final color = charging ? scheme.primary : scheme.onSurfaceVariant;
  final start = (s['startLevel'] as num?)?.toInt(),
      end = (s['endLevel'] as num?)?.toInt();
  final delta = start == null || end == null ? null : end - start;
  final averagePower = (s['averagePowerW'] as num?)?.abs();
  return Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              charging ? Icons.bolt_rounded : Icons.battery_3_bar,
              size: 18,
              color: color,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                active
                    ? charging
                          ? s['status'] == 'Charging'
                                ? 'Charging now'
                                : 'Plugged in now'
                          : 'Discharging now'
                    : charging
                    ? 'Plugged-in session'
                    : 'Discharging session',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              delta == null ? '—' : '${delta > 0 ? '+' : ''}$delta%',
              style: TextStyle(color: color, fontSize: 20),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          durationLabel((s['endTime'] as num) - (s['startTime'] as num)),
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ((end ?? 0) / 100).clamp(0, 1),
            minHeight: 5,
            color: color,
            backgroundColor: color.withValues(alpha: .12),
          ),
        ),
        const SizedBox(height: 10),
        infoRow(
          context,
          '${start ?? '—'}% → ${end ?? '—'}%',
          metric(
            averagePower == null ? null : averagePower * (dualCell ? 2 : 1),
            s['averagePowerKind'] == 'single reading' ? 'W reading' : 'W avg',
            decimals: 2,
          ),
        ),
        infoRow(
          context,
          'Start · ${timeLabel(s['startTime'] as num)}',
          active ? 'Active' : 'End · ${timeLabel(s['endTime'] as num)}',
        ),
        if (s['gap'] == true)
          const Text(
            'Recording paused; unobserved time is excluded.',
            style: TextStyle(fontSize: 10),
          ),
        if (s['averagePowerKind'] == 'sample average')
          const Text(
            'Power is the average of the saved samples.',
            style: TextStyle(fontSize: 10),
          ),
      ],
    ),
  );
}

class BarsPainter extends CustomPainter {
  BarsPainter(this.values, this.labelColor);
  final List<double?> values;
  final Color labelColor;
  @override
  void paint(Canvas canvas, Size size) {
    final max = math.max(100.0, values.whereType<double>().fold(0.0, math.max));
    final paint = Paint()
      ..color = labelColor.withValues(alpha: .12)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final slot = size.width / values.length;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null || value <= 0) continue;
      final rect = Rect.fromLTWH(
        i * slot + slot * .2,
        size.height * (1 - value / max),
        slot * .6,
        size.height * value / max,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        Paint()..color = labelColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BarsPainter oldDelegate) => true;
}

class _AppearanceSetting extends StatelessWidget {
  const _AppearanceSetting({required this.c});
  final BatteryController c;

  @override
  Widget build(BuildContext context) {
    final current = AppAppearance.fromSetting(c.settings['theme']);
    return ListTile(
      key: const ValueKey('appearance-setting'),
      title: const Text('Theme'),
      subtitle: Text(current.label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final selected = await showModalBottomSheet<AppAppearance>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (sheet) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      'Theme',
                      style: Theme.of(sheet).textTheme.titleLarge,
                    ),
                  ),
                  for (final option in AppAppearance.values)
                    ListTile(
                      selected: option == current,
                      leading: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: option.preview(sheet).surface,
                          border: Border.all(
                            color: Theme.of(sheet).colorScheme.outline,
                          ),
                        ),
                        child: Icon(
                          Icons.circle,
                          size: 14,
                          color: option.preview(sheet).primary,
                        ),
                      ),
                      title: Text(option.label),
                      subtitle: Text(option.description),
                      trailing: option == current
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () => Navigator.pop(sheet, option),
                    ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        );
        if (selected != null && selected != current && context.mounted) {
          await runAction(context, () => c.save('theme', selected.setting));
        }
      },
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.c});
  final BatteryController c;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
    children: [
      const SectionLabel('Alert sounds'),
      Column(
        children: [
          toggle(context, 'Alarm sound', 'sound'),
          _alertSound(
            context,
            'charge',
            'Charging limit',
            'Charging limit voice',
          ),
          _alertSound(
            context,
            'heat',
            'Battery temperature',
            'Battery temperature voice',
          ),
          _alertSound(context, 'low', 'Low battery', 'Low battery voice'),
        ],
      ),
      const SectionLabel('Alerts & thresholds'),
      Column(
        children: [
          alert(
            context,
            'Charging limit',
            'chargeAlert',
            'chargeLimit',
            50,
            100,
            '%',
            'Notify when charging reaches the target',
          ),
          const Divider(height: 32),
          alert(
            context,
            'Low battery',
            'lowAlert',
            'lowLimit',
            5,
            50,
            '%',
            'Optional extra alert · off by default',
          ),
          const Divider(height: 32),
          alert(
            context,
            'Battery temperature',
            'heatAlert',
            'heatLimit',
            35,
            50,
            '°C',
            'Warn when the battery gets too warm',
          ),
          ListTile(
            key: const ValueKey('heat-reminder-interval'),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Temperature reminder interval',
              style: TextStyle(fontSize: 16),
            ),
            subtitle: Text(
              'Remind again after snoozing: ${c.settings['heatReminderMinutes']} minutes',
              style: const TextStyle(fontSize: 14),
            ),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () async {
              final minutes = await showDialog<int>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('Temperature reminder interval'),
                  children: List.generate(
                    30,
                    (i) => SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, i + 1),
                      child: Text('${i + 1} ${i == 0 ? 'minute' : 'minutes'}'),
                    ),
                  ),
                ),
              );
              if (minutes != null && context.mounted) {
                await runAction(
                  context,
                  () => c.save('heatReminderMinutes', minutes),
                );
              }
            },
          ),
        ],
      ),
      const SectionLabel('Battery monitoring'),
      _BackgroundAlertsControl(c: c),
      SwitchListTile(
        key: const ValueKey('background-monitor-settings'),
        title: const Text('Monitor battery', style: TextStyle(fontSize: 16)),
        subtitle: Text(
          c.monitoringEnabled && !c.monitoring
              ? 'Monitoring paused. Toggle off and on to retry.'
              : c.monitoring
              ? 'Recording readings and updating your notification.'
              : 'Record readings and show them in a notification.',
        ),
        value: c.monitoringEnabled,
        onChanged: (enabled) =>
            runAction(context, () => c.setMonitoring(enabled)),
      ),
      const SectionLabel('Charging dashboard'),
      Column(
        children: [
          toggle(
            context,
            'Enable charging dashboard',
            'chargingDashboard',
            subtitle:
                'Open fullscreen while plugged in. Your phone stays locked if already locked.',
          ),
          toggle(
            context,
            'Charging dashboard on lock screen',
            'chargingScreenSaver',
            subtitle:
                'Show Fittery while charging and idle. Select it in Android’s screen saver settings.',
          ),
          if (c.flag('chargingScreenSaver'))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: OutlinedButton.icon(
                key: const ValueKey('screen-saver-setup'),
                onPressed: () =>
                    runAction(context, () => c.action('screenSaverSettings')),
                icon: const Icon(Icons.settings_display_outlined),
                label: const Text('Set up Android screen saver'),
              ),
            ),
          if (c.flag('chargingDashboard'))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: ChargingDashboardEntry(c: c),
            ),
        ],
      ),
      const SectionLabel('Units & calibration'),
      Column(
        children: [
          toggle(
            context,
            'Fahrenheit',
            'fahrenheit',
            subtitle: 'Display temperature in °F',
          ),
          toggle(
            context,
            'Millivolts',
            'millivolts',
            subtitle: 'Display voltage in mV',
          ),
          toggle(
            context,
            'Dual-cell battery',
            'dualCell',
            subtitle: 'Double voltage and power for series cells',
          ),
          choice(context, 'Current reporting', 'currentUnit', [
            'Auto',
            'µA',
            'mA',
          ], Icons.swap_horiz_rounded),
          choice(context, 'Current polarity', 'currentPolarity', [
            'Auto',
            'Standard',
            'Inverted',
          ], Icons.swap_vert_rounded),
        ],
      ),
      const SizedBox(height: 9),
      Text(
        'Auto uses stable units and checks sustained charge-counter changes. A negative value means net charge is leaving the battery, even when power is connected. See Diagnostics below for raw readings.',
        style: TextStyle(
          fontSize: 14,
          height: 1.6,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SectionLabel('Notifications'),
      Column(
        children: [
          NotificationElementsTile(controller: c),
          ListTile(
            title: const Text(
              'Notification refresh interval',
              style: TextStyle(fontSize: 16),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Updates the monitor notification. Recording stays at 3 seconds. Android may delay updates while asleep.',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 4),
                DropdownButton<int>(
                  isExpanded: true,
                  itemHeight: null,
                  key: const ValueKey('notification-refresh-interval'),
                  value:
                      (c.settings['notificationIntervalSeconds'] as num?)
                          ?.toInt() ??
                      1,
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 second')),
                    DropdownMenuItem(value: 3, child: Text('3 seconds')),
                    DropdownMenuItem(value: 5, child: Text('5 seconds')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      runAction(
                        context,
                        () => c.save('notificationIntervalSeconds', value),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          toggle(context, 'Show on lock screen', 'lockScreen'),
          ListTile(
            title: const Text(
              'System notifications',
              style: TextStyle(fontSize: 16),
            ),
            subtitle: Text(
              c.notificationsAllowed
                  ? 'Allowed'
                  : 'Allow notifications for visible alerts',
              style: const TextStyle(fontSize: 14),
            ),
            trailing: const Icon(Icons.open_in_new, size: 16),
            onTap: () =>
                runAction(context, () => c.action('notificationSettings')),
          ),
        ],
      ),
      const SectionLabel('Recording history'),
      Column(
        children: [
          toggle(
            context,
            'Keep recordings until I delete them',
            'keepRecordings',
            subtitle:
                'Turning this off deletes completed recordings older than 30 days.',
          ),
          ListTile(
            title: const Text(
              'Past recordings',
              style: TextStyle(fontSize: 16),
            ),
            subtitle: const Text(
              'Browse by date, view graphs, rename or delete',
              style: TextStyle(fontSize: 14),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Past recordings')),
                  body: AnimatedBuilder(
                    animation: c,
                    builder: (_, _) => HistoryPage(c: c),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      const SectionLabel('Android settings'),
      Column(
        children: [
          ListTile(
            title: const Text(
              'Battery optimization',
              style: TextStyle(fontSize: 16),
            ),
            subtitle: Text(
              c.optimized
                  ? 'Unrestricted background access'
                  : 'Review background restrictions in Android settings',
              style: const TextStyle(fontSize: 14),
            ),
            trailing: const Icon(Icons.open_in_new, size: 16),
            onTap: () =>
                runAction(context, () => c.action('batteryOptimization')),
          ),
          ListTile(
            title: const Text(
              'Autostart & background access',
              style: TextStyle(fontSize: 16),
            ),
            subtitle: const Text(
              'Help for Xiaomi, OnePlus and other devices',
              style: TextStyle(fontSize: 14),
            ),
            onTap: () async {
              await showDialog<void>(
                context: context,
                builder: (ctx) => DecisionDialog(
                  title: const Text('Keep monitoring running'),
                  content: const Text(
                    'In your phone’s app settings, allow autostart or auto-launch, set battery usage to unrestricted, and allow notifications. On MIUI / HyperOS, also lock Fittery in recent apps if monitoring is interrupted.\n\nNames and availability vary by manufacturer.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        runAction(context, () => c.action('appSettings'));
                      },
                      child: const Text('App settings'),
                    ),
                  ],
                ),
              );
            },
          ),
          ListTile(
            title: Text(
              'Clear all recordings',
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            onTap: () async {
              final clear = await showDialog<bool>(
                context: context,
                builder: (ctx) => DecisionDialog(
                  title: const Text('Clear all history?'),
                  content: const Text(
                    'This permanently removes all recordings and saved readings from this device. If monitoring is on, a new recording will begin.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(
                        'Clear history',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              if (clear == true && context.mounted) {
                await runAction(context, () => c.action('clearHistory'));
              }
            },
          ),
        ],
      ),
      const SectionLabel('Appearance'),
      _AppearanceSetting(c: c),
      const SizedBox(height: 12),
      OutlinedButton(
        key: const ValueKey('view-welcome-tutorial'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (routeContext) => OnboardingPage(
              c: c,
              replay: true,
              onFinished: () => Navigator.of(routeContext).pop(),
            ),
          ),
        ),
        child: const Text('Replay welcome tutorial'),
      ),
      AboutSection(c: c),
      Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Image.asset(
          'FitteryTransparentSplash_512x512.png',
          height: 228,
          semanticLabel: 'Fittery. Know your battery.',
        ),
      ),
    ],
  );

  Widget toggle(
    BuildContext context,
    String label,
    String key, {
    String? subtitle,
  }) => SwitchListTile.adaptive(
    key: ValueKey('setting-$key'),
    title: Text(label, style: const TextStyle(fontSize: 16)),
    subtitle: subtitle == null
        ? null
        : Text(subtitle, style: const TextStyle(fontSize: 14)),
    value: c.flag(key),
    onChanged: (v) => runAction(context, () => c.save(key, v)),
  );

  Widget _alertSound(
    BuildContext context,
    String event,
    String title,
    String defaultName,
  ) {
    final playing = c.previewPlaying && c.previewEvent == event;
    final silent = c.settings['${event}ToneSource'] == 'silent';
    void edit() => _chooseAlarmTone(context, event, title);
    return ListTile(
      key: ValueKey('alarm-tone-$event'),
      title: Text(title, style: const TextStyle(fontSize: 16)),
      subtitle: Text(
        c.settings['${event}ToneName']?.toString() ?? defaultName,
        style: const TextStyle(fontSize: 14),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('alarm-preview-$event'),
            tooltip: playing ? 'Stop $title preview' : 'Preview $title sound',
            onPressed: c.previewBusy || silent
                ? null
                : () => runAction(context, () => c.togglePreview(event)),
            icon: Icon(
              playing ? Icons.stop_circle_outlined : Icons.play_circle_outline,
              color: silent ? null : Theme.of(context).colorScheme.primary,
            ),
          ),
          IconButton(
            tooltip: 'Edit $title sound',
            icon: const Icon(Icons.edit_outlined),
            onPressed: edit,
          ),
        ],
      ),
      onTap: edit,
    );
  }

  Future<void> _chooseAlarmTone(
    BuildContext context,
    String event,
    String title,
  ) async {
    final method = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '$title sound',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ListTile(
                  key: const ValueKey('alarm-tone-default'),
                  title: const Text('Default voice'),
                  subtitle: const Text(
                    'Use the included recording for this alert',
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'defaultTone'),
                ),
                ListTile(
                  key: const ValueKey('alarm-tone-system'),
                  title: const Text('System alarm tones'),
                  subtitle: const Text(
                    'Choose a system tone, default alarm, or Silent',
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'pickTone'),
                ),
                ListTile(
                  key: const ValueKey('alarm-tone-file'),
                  title: const Text('Choose audio file'),
                  subtitle: const Text(
                    'Choose music or another audio file saved on your phone',
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'pickAudioFile'),
                ),
                ListTile(
                  key: const ValueKey('alarm-tone-silent'),
                  title: const Text('Silent'),
                  subtitle: const Text(
                    'Keep the notification without an alarm sound',
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'silentTone'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (method != null && context.mounted) {
      await runAction(context, () => c.action(method, event: event));
    }
  }

  Widget choice(
    BuildContext context,
    String label,
    String key,
    List<String> options,
    IconData icon,
  ) => ListTile(
    title: Text(label, style: const TextStyle(fontSize: 16)),
    subtitle: Text(
      c.settings[key].toString(),
      style: const TextStyle(fontSize: 14),
    ),
    trailing: const Icon(Icons.chevron_right, size: 18),
    onTap: () async {
      final value = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ...options.map(
                  (o) => ListTile(
                    title: Text(o),
                    trailing: c.settings[key] == o
                        ? Icon(
                            Icons.check,
                            color: Theme.of(ctx).colorScheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.pop(ctx, o),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (value != null && context.mounted) {
        await runAction(context, () => c.save(key, value));
      }
    },
  );

  Widget alert(
    BuildContext context,
    String label,
    String enabledKey,
    String valueKey,
    double min,
    double max,
    String unit,
    String description,
  ) {
    return ThresholdControl(
      key: ValueKey(valueKey),
      id: valueKey,
      label: label,
      description: description,
      value: (c.settings[valueKey] as num).round(),
      min: min.round(),
      max: max.round(),
      unit: unit,
      presets: switch (valueKey) {
        'chargeLimit' => const [75, 80, 85],
        'lowLimit' => const [10, 15, 20],
        _ => const [38, 40, 45],
      },
      enabled: c.flag(enabledKey),
      onEnabledChanged: (v) => runAction(context, () => c.save(enabledKey, v)),
      onChanged: (v) => c.save(valueKey, v),
      statusText: valueKey == 'chargeLimit'
          ? chargingAlarmStatus(c)
          : c.flag(enabledKey)
          ? 'Alarm on'
          : 'Alarm off · target saved',
    );
  }
}

class _BackgroundAlertsControl extends StatefulWidget {
  const _BackgroundAlertsControl({required this.c});
  final BatteryController c;
  @override
  State<_BackgroundAlertsControl> createState() =>
      _BackgroundAlertsControlState();
}

class _BackgroundAlertsControlState extends State<_BackgroundAlertsControl> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => SwitchListTile(
    key: const ValueKey('background-alerts-settings'),
    contentPadding: EdgeInsets.zero,
    title: const Text('Background Alerts'),
    subtitle: Text(
      widget.c.backgroundAlertsEnabled
          ? widget.c.backgroundAlertsRunning
                ? 'Battery and temperature alerts are active.'
                : 'Waiting to start. Toggle off and on to retry.'
          : 'Get level and temperature alerts without recording.',
    ),
    value: widget.c.backgroundAlertsEnabled,
    onChanged: busy
        ? null
        : (value) async {
            setState(() => busy = true);
            try {
              await runAction(
                context,
                () => widget.c.setBackgroundAlerts(value),
              );
            } finally {
              if (mounted) setState(() => busy = false);
            }
          },
  );
}
