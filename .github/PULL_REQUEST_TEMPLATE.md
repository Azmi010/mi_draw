## Summary
Describe the changes in this PR and link any related issue or task ID (e.g., `T1.01`).

## Checklist
- [ ] `dart format --output=none --set-exit-if-changed lib test tool example/lib example/test` passes
- [ ] `dart run tool/check_core_imports.dart` passes (`lib/src/core/` has no `package:flutter` or `dart:ui` imports)
- [ ] `flutter analyze --fatal-infos` passes (root and `example/`)
- [ ] `flutter test` passes (and golden/unit tests added for new behavior)
- [ ] Documentation / ADR updated if architectural decisions changed
