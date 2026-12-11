# MyYatra cloud catalog rollout

The target is the Firestore `(default)` database in `myyatra-8ebf0` (`nam5`).
On 2026-11-29 the approved release imported 77 districts and the initialized
Place reference marker in one create-only commit. No counters were needed
because the Places collection was empty. Ruleset
`b4bbfb50-0566-46dd-b326-78177e0d7aab` matched the reviewed rules on readback.
Unauthenticated catalog reads returned all 77 districts. Unauthenticated
reads of the internal marker remained denied.

Pixel 8 cloud verification exercised the administrator dashboard and both
management routes. District search, province filtering, and form validation
were checked with the imported catalog. Destructive District operations were
covered by the isolated emulator suite.

The approved live Place smoke test used
`places/kaski--myyatra-qa-smoke-test`. Firestore confirmed creation with
Kaski's count at one, an edit with the count still at one, and removal
with the count back at zero. The zero-count ledger document was retained.
All 77 district documents still had their original import update times.

## Preflight

- Validate `district-content-review.json`. Identity, description, categories
  and provenance are required for import. Unknown optional travel fields stay
  absent, and import sets the required update timestamp.
- Confirm the team's approved policy and deployment scope. The candidate
  `firestore.rules` adds public catalog reads, boolean-claim administrator
  writes, reference protection and protected research provenance. It also
  includes owner-private profiles and traveler records and author-only review
  writes. The fallback denies paths outside these workflows.
- No composite indexes are needed for the current list listeners, local filters,
  document lookups, or transactions. Revisit indexes when adding new queries.
- Save the active cloud rule source and its release identity outside the
  repository. Prepare a separate Firebase config pointing at the saved rules.
  Record the dry-run report before authorizing any imports.

## Commands for an approved rollout

From the repository root with operator ADC and no Firestore emulator override:

```powershell
node tooling/firestore-rules-tests/prepare-district-catalog.mjs --validate .\tooling\firestore-rules-tests\district-content-review.json
node tooling/firestore-rules-tests/prepare-district-catalog.mjs --dry-run .\tooling\firestore-rules-tests\district-content-review.json myyatra-8ebf0
$env:MYYATRA_APPROVED_CLOUD_PROJECT = 'myyatra-8ebf0'
node tooling/firestore-rules-tests/prepare-district-catalog.mjs --apply .\tooling\firestore-rules-tests\district-content-review.json myyatra-8ebf0
Remove-Item Env:MYYATRA_APPROVED_CLOUD_PROJECT
firebase deploy --only firestore:rules --project myyatra-8ebf0
```

The apply transaction creates only missing canonical district documents and an
absent `internal/placeReferenceIndex` marker with any required
`districtPlaceCounts/{districtId}` records. It checks existing district identities,
Place references, marker and counter consistency. It does not create Places or
overwrite any existing documents. Source, review date, per-field links and
local-confirmation notes are preserved in the public `research` map. Clients
cannot edit that provenance map.

Run the dry run again and verify all 77 expected districts are readable before
enabling the cloud mutation services in the application. Continue configuring
emulator and cloud builds independently. The same boolean claim and deployed
server rules must authorize writes regardless of client configuration.

The Android debug launch flag is `--dart-define=MYYATRA_USE_CLOUD_FIREBASE=true`.
Cloud mutation controls require an administrator session and a successful
server read of the initialized reference marker.

## Cloud verification and rollback

Agree on exact test IDs separately from the catalog itself. After release,
verify administrator and denied non-administrator operations, including
inconsistent counters and district deletion protection. A full 77-district
catalog has no unused canonical district ID. Verify live District create/delete
using an approved temporary canonical record before importing its final catalog
record, or keep that mutation verification in the isolated emulator. Never
delete a seeded catalog district to make room for a smoke test.

If a release must be rolled back, disable cloud mutation wiring and restore the
saved rules with `firebase deploy --only firestore:rules --config PATH_TO_SAVED_CONFIG --project myyatra-8ebf0`.
Leave imported catalog data intact. Remove only explicitly approved, identified
test records using their normal reference-safe deletion operations.

## Traveler integration boundaries

- District pages can subscribe to `DistrictService.watchDistrict(id)`.
  Recommendations can consume `DistrictService.getDistricts()` for refreshed
  district fields and experience categories. Normalize the cost range to
  numeric bounds before using it for automated budget filtering.
- District pages and the visit picker can subscribe to
  `PlaceService.getPlacesForDistrict(id)`. At visit creation, copy
  `PlaceModel.toVisitSnapshot()`. Its `placeId`, `placeName`, and `districtId`
  keys match the visit model on `origin/lok`. Display the saved `placeName`
  for historical visits even when the catalog link no longer resolves. The
  catalog never writes into visit collections.
- Before enabling district deletion for a cloud with traveler references,
  agree on which dependent records block deletion and how they are indexed.
  The current implementation enforces Place dependencies. The other traveler
  workflows and their account-level permissions are outside this change.
