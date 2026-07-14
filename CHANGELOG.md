# Changelog

All notable changes to this project will be documented in this file.

## [0.1.1] - 2026-07-14

### Fixed

- Keep the dimming surface continuously composited while switching Spaces to prevent a bright flash before the overlay appears.
- Preserve readable menu bar controls while using the higher transition-safe overlay level.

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
