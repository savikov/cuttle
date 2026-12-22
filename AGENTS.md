# Working on cuttle

cuttle is a macOS 15+ menu bar app. It converts local files on the user's Mac.
Keep the product name lowercase in the interface and documentation.

## Before editing

- Read the relevant code and check `git status --short`. Preserve existing work.
- State assumptions that affect the result. If the request has multiple plausible meanings, explain the tradeoffs and clarify before choosing.
- For a multi-step task, give a short plan and a concrete check for each step. For a bug, reproduce it first and repeat the same check after the fix.

## Keep changes focused

- Choose the simplest change that meets the request. Match nearby code and avoid unrelated cleanup, new dependencies, and speculative options.
- Remove unused code introduced by your changes. Leave unrelated findings for a separate discussion.
- Keep each edit traceable to the request. Review the diff before handing it over.

## Project map

| Path | Responsibility |
| --- | --- |
| `App/` | AppKit menu bar integration, SwiftUI panels, drag handling, and settings |
| `Core/` | Selection, format choices, conversion jobs, and output paths |
| `Engines/` | Native macOS conversions and bundled FFmpeg and LibreOffice workers |
| `Tests/ConversionTests.swift` | Standalone conversion tests, kept out of the app target |
| `Scripts/` | Runtime preparation, packaging, and verification |
| `Vendor/` | Third-party animation packages with their own licenses |

Keep conversion offline. Preserve originals, handle output name collisions, and keep external workers isolated as described in [Engine isolation](docs/security.md).
When changing project files or targets, update `project.yml` and regenerate `Converter.xcodeproj` with XcodeGen. Review the generated diff.

## Verify the change

Run these commands from the repository root on a Mac with Xcode, the macOS 26 SDK or later, and the Metal Toolchain.

```sh
mkdir -p build
xcodebuild -project Converter.xcodeproj -scheme Converter -configuration Release \
  -derivedDataPath build ONLY_ACTIVE_ARCH=YES build
swiftc -swift-version 6 Core/*.swift Engines/*.swift Tests/ConversionTests.swift -o build/conversion-tests
build/conversion-tests
git diff --check
```

The Xcode build alone omits the external engines. For changes to those engines or packaging, follow the [bundled runtime instructions](docs/build.md) and test the extracted app with `--require-bundled-runtime` in the separate test harness.

For menu changes, check an actual click, a second click, Escape, and a click outside. Check light and dark appearances and Reduce Motion. For conversion changes, cover mixed inputs, errors, and a second drop after success.

Report what passed, what failed, and what remains untested. Distinguish a successful build from a launch on physical hardware.

## Documentation and releases

- Update [the format table](docs/formats.md) when supported formats change. Record user-visible changes in [the changelog](CHANGELOG.md).
- Keep local recordings, test captures, personal paths, private project notes, and generated binaries out of source control.
- Push or publish only when requested. Follow the [release process](docs/releasing.md) and verify that the tag, source archive, and downloads correspond to the tested revision.
