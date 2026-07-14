# Changelog

All notable changes to this project will be documented in this file.

## [0.1.1] - 2026-07-14

### Fixed

- Keep the dimming surface at the screen-saver window level so it remains composited above full-screen Spaces.
- Preserve readable menu bar controls while using the higher transition-safe overlay level.
- Prevent a second app copy from independently applying display curves.
- Restore only Polumrak-owned display curves on the next launch if the app was interrupted, without overwriting a newer curve from another service.

### Added

- Add an optional experimental “Smooth fullscreen” mode that splits attenuation between a safety overlay and up to 55% display-curve reduction, reducing full-screen flashes and potentially dimming the hardware cursor.
- Fall back to the regular overlay automatically when a display rejects the transfer curve.

## [0.1.0] - 2026-07-14

> Distribution note: the attached beta is ad hoc signed and not notarized by Apple. Building from source is the safest option. Gatekeeper may require the standard “Open Anyway” flow for the prebuilt archive.

### Added

- Menu bar controls for below-minimum software dimming.
- Logarithmic five-stop dimming curve with a non-black safety limit.
- Multi-display, Spaces, and full-screen support.
- Reading, Night, and Deep presets.
- Overnight scheduling and launch at login.
- Global `⌃⌥⌘0` emergency disable shortcut.
- Experimental white-point reduction with transactional restoration.
- Universal Apple silicon and Intel Release build.
- Unit and regression tests for dimming, schedules, safety pauses, and control normalization.

[0.1.0]: https://github.com/YourJeisus/polumrak-macos/releases/tag/v0.1.0
[0.1.1]: https://github.com/YourJeisus/polumrak-macos/releases/tag/v0.1.1
