## Summary
<!-- Briefly describe what this Pull Request changes and why. -->

**Linked Issue:** Closes #<!-- issue number -->

## Type of Change
- [ ] Bug fix (non-breaking change that fixes an issue)
- [ ] New feature (non-breaking change that adds functionality)
- [ ] Documentation / Biologist User Guide update
- [ ] Refactor / CI / Repository tooling

## Definition of Done Checklist
Before requesting review, please verify:
- [ ] I ran `dart run build_runner build --delete-conflicting-outputs` (if Drift/generated code changed) and did **not** commit `*.g.dart` files.
- [ ] `dart format --output=none --set-exit-if-changed .` passes locally.
- [ ] `flutter analyze` passes with zero warnings or errors.
- [ ] `flutter test` passes locally, and new logic includes unit/widget tests (or a regression test for bug fixes).
- [ ] Heavy work (audio decoding, FFT, `.frogpack.zip` I/O, DB writes) stays off the main UI thread.
- [ ] Relevant documentation (`docs/user_guide/`, `API_CONTRACT.md`, or `SPECIES_PACK_SPEC.md`) is updated if user-facing behavior or contracts changed.

## Screenshots / Notes for Reviewers (Optional)
<!-- Add screenshots, spectrogram captures, or testing notes here. -->