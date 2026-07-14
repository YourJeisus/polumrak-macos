<p align="center">
  <img src="Design/AppIcon.svg" width="128" height="128" alt="Polumrak app icon">
</p>

<h1 align="center">Polumrak</h1>

<p align="center">
  A native macOS menu bar utility that visually dims displays below the hardware minimum.
</p>

<p align="center">
  <a href="README.ru.md">Русский</a> ·
  <a href="https://github.com/YourJeisus/polumrak-macos/releases">Releases</a> ·
  <a href="LICENSE">MIT License</a>
</p>

[![CI](https://github.com/YourJeisus/polumrak-macos/actions/workflows/ci.yml/badge.svg)](https://github.com/YourJeisus/polumrak-macos/actions/workflows/ci.yml)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-2d2a26)
![Swift 6](https://img.shields.io/badge/Swift-6-f0944d)
[![MIT License](https://img.shields.io/badge/license-MIT-c98955)](LICENSE)

## Features

> The interface is currently in Russian. Localization contributions are welcome.

- logarithmic software dimming from 100% down to 3.1% remaining light;
- all connected displays, Spaces, and full-screen apps;
- Reading, Night, and Deep presets;
- schedules that work across midnight;
- native launch-at-login support;
- global `⌃⌥⌘0` emergency disable shortcut;
- optional experimental Smooth fullscreen mode for full-screen Space transitions;
- experimental white-point reduction through public display transfer APIs;
- no analytics, advertising, or network requests.

## Install

### Prebuilt beta

Download the ZIP from [GitHub Releases](https://github.com/YourJeisus/polumrak-macos/releases), extract it, and move `Polumrak.app` to Applications.

The current beta is ad hoc signed and not yet notarized by Apple. Gatekeeper may block its first launch. Building from source is the safest option. If you trust this repository and choose to run the beta, use the standard macOS “System Settings → Privacy & Security → Open Anyway” flow documented by [Apple Support](https://support.apple.com/guide/mac-help/mh40616/mac).

A warning-free downloadable build requires an Apple Developer ID certificate and notarization.

### Build from source

Requirements:

- macOS 13 or newer;
- Xcode 26 (known-good: Xcode 26.6);
- XcodeGen 2.45.3 only when regenerating the project.

Open `Polumrak.xcodeproj` in Xcode and run the `Polumrak` scheme, or run:

```sh
xcodebuild test \
  -project Polumrak.xcodeproj \
  -scheme Polumrak \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
```

Create a local ad hoc Release build:

```sh
xcodebuild build \
  -project Polumrak.xcodeproj \
  -scheme Polumrak \
  -configuration Release \
  -destination 'platform=macOS' \
  CONFIGURATION_BUILD_DIR="$PWD/dist" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY=- \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  DEVELOPMENT_TEAM=
```

## How it works

The primary mode creates one transparent, input-pass-through window above each display. A logarithmic five-stop exposure curve limits the minimum to 3.1% remaining light, so the app cannot create a fully black screen.

Smooth fullscreen divides attenuation between the public display transfer curve and a non-zero safety overlay. The display-level part is independent of Spaces and may also affect a hardware-composited cursor; the safety overlay prevents the steady-state screen from returning to full brightness when macOS accepts a curve without visibly applying it. The regular overlay is used automatically if the API rejects the curve.

Experimental display-curve changes are applied transactionally and restored on disable, display changes, app termination, and recovery after an interrupted previous run. Only one app copy may control the curve at a time.

## Limitations

- Dimming is software-based; it does not change the physical backlight.
- The filter may appear in screenshots and screen recordings.
- Login and other protected macOS surfaces are not dimmed.
- macOS may composite the pointer in a separate hardware plane, so cursor dimming is display-dependent and is not guaranteed.
- On some newer Macs running macOS 26, the system accepts and reads back a display transfer curve without producing a visible change. Regular dimming is unaffected; Smooth fullscreen then retains only its safety-overlay portion.
- Night Shift, True Tone, ColorSync, and other display utilities may interact with experimental white-point reduction.

## Privacy

Polumrak does not use the network, include analytics, or send data to the developer. Preferences remain local in `UserDefaults`. The app runs in App Sandbox.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please follow [SECURITY.md](SECURITY.md) when reporting vulnerabilities.

The source code and original project artwork are available under the [MIT License](LICENSE).
