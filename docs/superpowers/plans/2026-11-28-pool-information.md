# Pool information implementation plan

> Execute inline with superpowers:executing-plans. Review the complete change after implementation.

**Goal:** Implement approved priorities 1–4 using verified operation data.
**Architecture:** Backward-compatible schedule/source models, cached catalog, Firebase Analytics events, authenticated issue reports, existing Flutter screens and curated Bucheon region.
**Tech Stack:** Flutter/Dart, Firestore, SharedPreferences, Firebase Analytics.
**Spec:** docs/superpowers/specs/2026-11-28-pool-information-design.md

## Constraints
Preserve existing dirty changes; do not alter base pool data. No runtime text parsing, guessed holiday openings, push alerts or broad refactoring. User-approved Firebase writes may proceed with preconditions and read-back verification. No commits or pushes are required.

## Review focus
- Sunday ordinal and public-holiday precedence.
- Stale or malformed schedules must not produce positive today guidance.
- Monthly registration and entry restrictions must remain visible.
- Manual edits must invalidate structured data and provenance.
- Offline fallback, analytics failure and narrow screens must preserve browsing.

## Tasks
- [ ] 1. Add failing tests for schedule evaluation, source metadata and badges. Implement schedule/calendar models and enrich operation metadata.
- [ ] 2. Add catalog fixtures, cache and tests; curate structured records for existing verified pools and focused Bucheon coverage. Preserve source snapshots and verify migration input.
- [ ] 3. Add measured pool/favorite/region/source/report events with opt-out and tests. Implement issue submission, admin review and narrowly scoped rules.
- [ ] 4. Add list badges/filter, source buttons, verification date, favorites today section and regional collection entry. Test widgets including narrow screens.
- [ ] 5. Run full tests/analysis/build, review the change, fix material findings, publish compatible data/rules and verify server state. Document limitations and release steps.
