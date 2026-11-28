# Release Guide & Checklist (`mi_draw`)

Used for every release (`v0.1` through `v1.0` and beyond).

## Release Checklist

- [ ] All milestone tasks are complete and CI is green.
- [ ] Geometry golden tests pass (with any known exceptions documented).
- [ ] Benchmarks have been run with no significant regressions.
- [ ] Cross-platform testing completed per PRD (Android, iOS, Web; desktop when scheduled).
- [ ] `CHANGELOG.md` updated and version bumped according to semver.
- [ ] Reference Excalidraw version and supported schema version documented in `README.md`.
- [ ] `NOTICE` and `THIRD_PARTY_LICENSES` match the release contents (bundled fonts and ported code).
- [ ] `README.md` and dartdoc API docs updated, including known limitations.
- [ ] `dart pub publish --dry-run` is clean.
- [ ] Git tag created and package published to pub.dev.
- [ ] Package page and pub.dev score verified after publishing.
- [ ] ADRs written for any architectural decisions newly proven during the milestone.
