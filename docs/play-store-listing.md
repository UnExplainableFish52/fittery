## What’s new in 1.2.0 (27)

- A refreshed Settings header and introduction make Fittery easier to explore.
- Independent Background Alerts watches battery level and temperature without recording statistics.
- Monitor Mode retains recording, graphs, and its existing alarms.
- Full-width dialog actions improve readability.
- The Charging Dashboard starts enabled for new users; existing preferences are preserved.
- Updated FAQ explains setup, alerts, lock-screen behavior, and Android limitations.

# Fittery store listing draft

## App name

Fittery

## Short description

Battery insights, local history and charging alerts. Private and ad-free.

## Full description

Understand your phone's battery with clear live readings, local history, and alerts you control.

Fittery shows battery percentage, voltage, net current, battery-side power, temperature, and the hardware information Android makes available. Explore recent readings in interactive graphs and review observed charging and discharging sessions.

Set charging-target, low-battery, and temperature alerts with your preferred alarm tone. Optional background monitoring keeps recording while you use other apps, with a visible notification and a stop control.

• Live battery readings and interactive telemetry graphs
• Charging and discharging history stored on your phone
• Configurable charging, low-battery, and temperature alerts
• Optional live device-wide network activity on Dashboard
• System, dark, and AMOLED themes, plus temperature and voltage units
• No ads, accounts, analytics, or tracking SDKs

Your readings stay on your device. Monitor recordings save charging and discharging measurements locally. Browse by date, delete completed recordings, or choose whether to keep them or use 30-day expiry. New installations of v1.3.0 and later keep recordings until you delete them by default.

Some readings, including cycle count and capacity, depend on your device and may be unavailable. Battery-health percentages and time remaining are estimates. Power is measured at the battery and can differ from charger wattage. Charging-target alerts remind you to unplug; they cannot stop charging. Android and manufacturer background restrictions can interrupt monitoring.

Support: sharma@saksham.info.np
Privacy: https://saksham.info.np/fittery-privacy.html

## Release notes for 1.0.0 (16)

- New welcome screens with vibrant artwork and quick feature highlights.
- Clearer background-monitoring toggle.
- Charger reminders and quick access to charging reports.
- Interactive charts with scales and touch values across telemetry and reports.
- Choose local music or audio for alarms.
- Charge and temperature alarms default to 80% and 38°C; low-battery alerts stay optional.

## Previous release: 0.8.0 (15)

Initial Google Play test release of Fittery, with live battery readings, interactive telemetry, local charging history, and configurable alerts.

## Assets

- App icon: `store-assets/app-icon-512.png`, a 512 × 512, 32-bit RGBA copy of `misc/branding/FitteryLogo_512x512.png`. Decoded pixels match the supplied artwork.
- Feature graphic: `store-assets/feature-graphic-1024x500.png`, an opaque 24-bit PNG. Editable source is `store-assets/feature-graphic.svg`. Prepared and visually checked; owner review pending.
- Actual phone screenshots: Dashboard, Current graph, History with observed records, Settings/alerts. Use consistent theme and readable data; avoid example records or unsupported battery-health claims.
- Foreground-service video: follow the demonstration in `play-store-release.md`.

See `../store-assets/README.md` for verified dimensions, file formats, alternative text and regeneration instructions.

The public full description previously applied the ten-session and 72-hour cache limits to all history. Use the recording-retention wording above for production. Verify the linked public privacy policy and review the current Data safety and foreground-service declarations in Play Console.
