# Fittery Privacy Policy

<!-- Set the effective date to the publication date after confirming support-data access, safeguards, retention and deletion, and website processing. -->

Fittery is a free, ad-free, open-source Android battery monitor developed by Saksham Sharma. Its package is `com.fittery.tid52`. Official releases are available on [Google Play](https://play.google.com/store/apps/details?id=com.fittery.tid52) under fishydev52 and through the [Fittery GitHub repository](https://github.com/UnExplainableFish52/fittery). Contact [sharma@saksham.info.np](mailto:sharma@saksham.info.np) for privacy or support.

## Battery and device information

Fittery reads battery level, charging state, temperature, voltage, current, and available hardware readings such as cycle count, capacity, and charge counter. It uses these readings to show battery status, build graphs and summaries, estimate battery health and time remaining, and trigger alerts. The device information screen reads available model, Android version, hardware, memory, storage, and display specifications on demand. Fittery displays those device specifications without adding them to recordings. Raw-reading diagnostics are available on your device for troubleshooting.

## Network activity and data transmission

If you enable network activity, the Dashboard displays Android's device-wide upload and download counters as live rates while the Dashboard is visible. It uses available connection details such as connection type, metered status, Wi-Fi name, band, and link speed. Android may withhold some details. Fittery uses network-state and Wi-Fi-state permissions and requests neither location nor nearby-device permission for this feature. It neither runs internet speed tests nor inspects packet contents, browsing history, URLs, messages, or traffic by individual app. The network readings and connection details are temporary and are kept only in memory.

The release app has no Android Internet permission. It does not upload battery readings, recordings, preferences, alarm audio, or network information to the developer or remote services. It has no accounts, ads, analytics, tracking SDKs, or in-app crash reporting or diagnostic uploads.

## Recording, retention, and deletion

Monitor Mode saves timestamped charging and discharging measurements and session events in a private SQLite database. It targets a three-second sample interval. Settings, monitoring choices, and selected alarm-sound references are saved in private app preferences.

On a fresh install of **v1.3.0 and later**, Fittery keeps recordings until you delete them by default. **v1.2.1** defaults to automatic expiry. An update preserves a previously saved choice. With automatic expiry enabled, completed recordings become eligible for removal 30 days after they started. Cleanup runs during recording, when you view history, or when the retention setting changes, so removal can happen later. There is no recording-count limit. Active recordings are excluded from automatic expiry and individual deletion.

The separate legacy dashboard telemetry cache keeps at most ten sessions and expires them 72 hours after they started. Those limits apply to the cache.

Delete a completed recording in History or use **Clear all recordings** in Settings to remove the recordings and legacy cache. If Monitor Mode is still on, it starts a new recording after the clear. Clearing Fittery's storage in Android settings or uninstalling the app removes app-private recordings and settings. These actions leave the original audio files and previously sent support messages in place.

Fittery disables Android cloud backup for its app data and sets Android data extraction rules to exclude that data from device-to-device transfers. The phone manufacturer and Android control how system migration works.

## Notifications, background operation, and sounds

Monitor Mode records battery readings while the app is closed. The independent Background Alerts option processes battery updates for alerts without creating recordings. Both use Android foreground-service permissions and a visible status notification. You can enable or stop either feature in Fittery. The status notification also provides a stop control. Notification permission on Android 13 and later controls whether Fittery can post notifications. Lock-screen visibility depends on your Fittery and Android settings.

An app-specific permission protects internal Android broadcast receivers. Fittery uses Android's boot-completed permission to resume previously enabled recording or alerts after a reboot where Android permits. It can also restore those choices after an app update. Android and manufacturer restrictions can delay or interrupt monitoring. You set the charging-target, low-battery, and temperature thresholds. Charging-target alerts remind you to unplug. Fittery cannot stop charging.

You can use a built-in sound, select an Android alarm tone, or choose an audio file through Android's document picker. Fittery keeps the chosen file's name and reference and uses Android's read-only access to play the file. It neither copies the file into app storage nor scans your audio library.

## Support and external services

If you email the developer, the developer receives the address, message, and any screenshots, files, or diagnostic details you send to help answer the request or investigate a problem. Email is the private support channel. GitHub issues are public and can expose your username, report, and attachments. Copies of public reports may remain available after an edit or deletion.

Only Saksham Sharma accesses the developer's support inbox for Fittery. Support messages and attachments are kept in that inbox without a fixed retention period. The developer removes messages when clearing space or when you request deletion. The developer keeps no separate copies. Email providers may retain backups or other copies they control.

Privacy and developer website links open your browser. Android, Google Play, GitHub, email providers, browsers, and destination websites handle information through their own services. Google Play and Android may provide installation, performance, or crash reports to the developer through Play Console independently of Fittery's own data handling. See the [Google Privacy Policy](https://policies.google.com/privacy) and [GitHub Privacy Statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

## Security and privacy requests

Fittery stores recordings and preferences in Android's app-private storage. Device security and Android settings affect who can access local data. You can email the developer about voluntarily supplied information and request access, correction, or deletion, under applicable law. Depending on where you live, you may also have the right to restrict or object to processing, receive a portable copy, or complain to your data protection authority. Email providers and public platforms control their own copies. If you believe a child has sent personal information to the developer, use the same contact address to request review.

## Open source and measurement limitations

Fittery is licensed under the [GNU General Public License, version 3](https://github.com/UnExplainableFish52/fittery/blob/main/LICENSE). The license governs use, modification, and redistribution. Hardware, firmware, and Android affect which readings are available and how accurate they are. Battery-health, capacity, and remaining-time estimates are unsuitable for laboratory-grade diagnosis. The GPL v3 warranty and liability terms apply subject to applicable law and mandatory consumer protections.

## Policy updates

See the [public privacy policy](https://saksham.info.np/fittery-privacy.html) for the latest published revision.
