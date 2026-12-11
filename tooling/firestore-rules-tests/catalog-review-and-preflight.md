# District catalog review and cloud preflight

Reviewed on 2026-11-29. The draft in `district-content-review.json` keeps the
77 canonical IDs from the deployment template. Each row records its review
date, source links for populated fields, and a reason for each missing field.
Provincial and park recommendations apply to the named activity only.
Descriptions and experience tags describe that evidence and are not exhaustive.
A blank value means the evidence review did not establish the fact.

An entry tariff is not a total trip budget. Keep the cost field blank until a
dated estimate identifies its itinerary, traveler category and included costs.
The less-explored flag needs a product definition and comparable evidence.
Never default an unknown flag to false in the import. Review current access,
prices and safety with the original source before publication.

```powershell
node tooling/firestore-rules-tests/prepare-district-catalog.mjs --review tooling/firestore-rules-tests/district-content-review.json
node tooling/firestore-rules-tests/prepare-district-catalog.mjs --validate tooling/firestore-rules-tests/district-content-review.json
```

Review mode checks the draft structure and missing-field annotations offline.
Strict validation requires sourced core fields for every row. Approved unknown
optional fields are omitted on import. The importer refuses any invalid core
field or missing evidence annotation before initializing Firebase.

## Read-only findings

- `myyatra-8ebf0`, `(default)`, `nam5`, Firestore Native.
- The root collection listing returned no collections or continuation token.
  The Place reference marker returned not found. Recheck the project and
  snapshot immediately before rollout.
- The existing administrator account is enabled and has a boolean
  `admin: true` claim.
- The active ruleset `db03a311-7d24-4143-908a-c55c7aee577d` denies all client
  reads and writes. This is the rollback baseline as of the check.
- The candidate rules grant public catalog reads and require an administrator
  for validated mutations. They also include the teammate Firestore paths
  described below. Review public catalog and review access with the team.

## Teammate compatibility

The inspected `origin/development` rules are catalog-only. Its registration
screen writes `users/{uid}` after creating the Auth account. It sends
`fullName` but omits `displayName`, which Lok's profile validator requires.
Copying that validator as-is would still reject the development registration
payload. The `origin/lok`
application targets `users/{uid}`, owner-private `visits`,
`journalEntries`, `photos`, `journeyDna`, and public `reviews`. The combined
candidate reuses those paths, allows either observed registration payload, and
keeps unknown profile fields such as `admin` denied. Privacy and ownership were
tested against the combined candidate. Confirm the combined release with the
feature owners before deployment. Photo uploads also depend on Firebase
Storage and are outside the Firestore-only deployment.

Lok's insights engine matches category names exactly. It still scores
`History` and `Photography`, while the catalog uses `Historical` and
`Religious/Spiritual` to match the planning criteria. Coordinate the category
mapping with Lok so the new categories are scored intentionally. The candidate
preserves existing Journey DNA Firestore trait validation until that code
contract is agreed.

Lok's personal travel flows and their Firestore rules remain on that branch.
The catalog rollout does not merge, migrate, or provision those features.

## Lok's visit picker handoff

1. Inject the `PlaceService` using the same Firebase app as the signed-in
   traveler. In `VisitsScreen`'s add-visit dialog, use the canonical district
   ID as the input to `getPlacesForDistrict(id)`.
2. Resubscribe when the district changes and clear the previous Place
   selection. Render loading, empty, and retryable error states. Preserve
   existing free-text behavior only if it is an intentional separate option.
3. Save `PlaceModel.toVisitSnapshot()` into the existing `VisitModel` fields
   `placeId`, `placeName`, and `districtId`. Keep existing visit metadata and
   use the established `PersonalTravelService.addVisit` write path.
4. On history and edit screens, continue rendering the saved `placeName`.
   Never replace it with a fresh catalog lookup or clear it if the Place was
   deleted. Test this path with the teammate's owner-only Firestore rules.

For district pages, subscribe to `DistrictService.watchDistrict(id)` and
`PlaceService.getPlacesForDistrict(id)`. For recommendations, consume
`DistrictService.getDistricts()` and recalculate when its snapshot changes.
