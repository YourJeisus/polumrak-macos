# Contributing

Thanks for helping improve Polumrak.

## Development setup

- macOS 13 or newer
- Xcode 26 (known-good: Xcode 26.6)
- XcodeGen 2.45.3 only when regenerating the project

The generated `Polumrak.xcodeproj` is committed, so XcodeGen is not required for normal development.

## Before opening a pull request

1. Keep the app safe to disable at all times. The global `⌃⌥⌘0` emergency shortcut must continue to work.
2. Avoid private Apple APIs.
3. Preserve external ColorSync, Night Shift, and third-party display changes.
4. Add or update tests for behavior changes.
5. Run:

```sh
xcodebuild test \
  -project Polumrak.xcodeproj \
  -scheme Polumrak \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
```

If `project.yml` changes, regenerate the project with `xcodegen generate` and commit both files.

## Pull requests

Keep pull requests focused. Describe the user-visible effect, safety implications, tested macOS version, and connected display setup when relevant.

By contributing, you agree that your contribution is licensed under the MIT License.
