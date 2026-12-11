import 'package:flutter/material.dart';

class FitteryBrand extends StatelessWidget {
  const FitteryBrand({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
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
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Fittery',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.appBarTheme.titleTextStyle?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.6,
                  height: 1.1,
                ),
              ),
              Text(
                'Know your battery',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  height: 1.2,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

const developerName = 'TheIdealDev52';
const developerCredit = 'Saksham Sharma';
const supportEmail = 'sharma@saksham.info.np';
const privacyPolicyUrl = String.fromEnvironment(
  'PRIVACY_POLICY_URL',
  defaultValue: 'https://saksham.info.np/fittery-privacy.html',
);
const developerWebsiteUrl = String.fromEnvironment('DEVELOPER_WEBSITE_URL');

const privacyPolicyText = '''Fittery privacy policy

Developer: TheIdealDev52 (Saksham Sharma)
Contact: sharma@saksham.info.np
Last updated: October 29, 2026

Fittery reads battery measurements and basic device information to display battery status, estimate health and remaining time, record history, and deliver alerts.

Optional dashboard network activity reads Android's device-wide traffic counters and current connection information. It runs only while Dashboard is visible. Wi-Fi names appear only when Android makes them available without extra sensitive permissions. Network readings and names are not saved or uploaded. No internet speed tests are performed.

Battery samples, session records, preferences, and the selected alarm-tone reference are stored on your device. Fittery does not upload this information, create accounts, run analytics, display ads, or include tracking SDKs. The release app does not request Internet permission.

Notifications and the optional foreground service keep Monitor Mode or independent Background Alerts visible. Background Alerts processes battery broadcasts locally without recording statistics. You control alert settings and lock-screen visibility. The system alarm picker provides the tone you select; Fittery does not upload audio.

Monitor mode saves three-second battery measurements for both charging and discharging in the app's private database. Each monitor recording keeps its original data; graphs are generated when viewed. Recordings are kept until you delete them by default, with no count limit. If you turn off "Keep recordings until I delete them", completed recordings expire 30 days after creation. Active recordings are protected. Cleanup runs when recording or viewing history, so deletion can occur later if the app is not running. "Clear all recordings" removes all local recordings and the legacy telemetry cache. Uninstalling the app removes its private data. The legacy dashboard telemetry cache is separate and retains its existing short-term limits.

Website and privacy links, when configured, open your browser. The browser and destination website operate under their own privacy policies.

Battery readings depend on the device firmware. Health and time remaining are labeled estimates, not independent measurements of battery degradation.''';
