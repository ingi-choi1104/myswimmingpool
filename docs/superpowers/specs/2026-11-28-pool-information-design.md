# Pool information and today view

The user approved priorities 1–4 in chat: discover verified information in lists, show official sources and verification dates, measure use and improve a focused region, and structure schedules for a favorites-based today view.

## Approach
Extend the existing Flutter screens and Firestore operation documents. Keep existing human-readable fields and add structured schedules and source metadata. Use a bundled, cached operation catalog with a single collection subscription, rather than per-list-item reads. Use Firebase Analytics for aggregate events; do not upload search text, precise location, names, or report contents to Analytics. Reports remain authenticated and visible to the administrator.

Alternatives considered: parsing free-form schedule strings at runtime is unsafe; rewriting the app or adding a separate backend is unnecessary. The implementation choice is to curate the 19 existing official records into structured data and preserve their original descriptions.

## Scope and decisions
- Badges distinguish daily free swim, monthly membership, facility hours, and unconfirmed data. Filter only actually confirmed daily schedules.
- Official source buttons only accept HTTP(S); source verification date is distinct from edit date.
- Today is evaluated in Korea time. Handle Sunday ordinals, public holidays, date ranges, restricted entry and monthly-only sessions. Missing, expired, incomplete or unsupported calendar data produces a confirmation message, never a guessed opening.
- Favorites get a first-screen today section. No notifications or date/time search in this change.
- Bucheon is an initial curated region because three operator-confirmed public facilities are already available, not because usage has proved popularity. Show the curated subset clearly, without claiming all local pools are covered. Measure region selection and pool engagement so later prioritization can be evidence-based.
- Provide quick information-error reports and administrator resolution. Manual text edits invalidate previous structured schedules and official verification metadata.
- Preserve all existing unrelated changes and the 1,457-pool base dataset. Work on codex/pool-information-and-today in the current checkout; the dirty checkout contains essential previously implemented features.
- Firestore enrichment must use update-time preconditions, retain readable fields and provenance, and be verified after publishing.

## Verification
Test closure/holiday precedence, restricted and monthly-only entry, invalid/expired input, badge filtering, source metadata, catalog fallback, analytics opt-out, and widget layouts at narrow widths. Run Flutter tests, analysis and an Android build. Keep source fixtures and migration receipts.
