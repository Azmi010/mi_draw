# Contributing to `mi_draw`

Thank you for your interest in contributing to `mi_draw`!

## Prerequisites

- **Dart:** `^3.14.0`
- **Flutter:** `>=3.50.0`
- **Node.js & Chrome/Chromium:** Optional, only needed when regenerating Excalidraw `v0.18.1` oracle fixtures (`tool/regenerate_oracle.dart`).

## Project Structure & Boundaries

- `lib/src/core/`: Pure Dart models, JSON serialization/restoration, geometry, seeded rough/freehand generators, hit-testing, reconciliation, and delta history. **Must not** import `package:flutter` or `dart:ui` (enforced in CI via `tool/check_core_imports.dart`).
- `lib/src/render/`: `CustomPainter` layers, `ShapeCache`, viewport culling, and PNG/SVG export.
- `lib/src/editor/`: Gesture arena, tools, text overlay editor, toolbar, and property panels.
- `tool/`: Developer scripts (oracle harness, core import boundary check, benchmark harness).

## Development Checks

Run these checks locally before opening a pull request (matching `.github/workflows/ci.yml`):

```bash
dart format lib test tool example/lib example/test
dart format --output=none --set-exit-if-changed lib test tool example/lib example/test
dart run tool/check_core_imports.dart
flutter analyze --fatal-infos
flutter analyze --fatal-infos example
flutter test --coverage
cd example && flutter test
```

> **Note:** `spikes/` and `test/fixtures/oracle/` are gitignored and not
> present in CI. Any test reading oracle/spike files must check `existsSync()`
> and call `markTestSkipped(...)` when absent.

## Oracle Fixtures

When adding or updating `.excalidraw` fixtures in `test/fixtures/`, regenerate the reference outputs from the pinned Excalidraw `v0.18.1` oracle:

```bash
dart run tool/regenerate_oracle.dart
```

## Documentation & ADRs

- Record notable architectural decisions as ADRs in `docs/adr/`.
- Keep [docs/api-reference.md](./docs/api-reference.md) in sync with any public API changes (breaking changes require a major version bump under semver).
- Follow [docs/RELEASING.md](./docs/RELEASING.md) for releases.

## License

By contributing, you agree that your contributions will be licensed under the [MIT License](./LICENSE).
