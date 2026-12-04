# Trip-planning preferences and recommendations

Travelers can save a budget range, a near/medium/far reach, a preferred season,
and a starting district. The values live in the owner-private document
`users/{uid}/preferences/planning`:

```text
budgetMin, budgetMax: integers in NPR
distance: 'near' (up to 100 km) | 'medium' (up to 250 km) | 'far' (no limit)
season: 'spring' | 'monsoon' | 'summer' | 'winter' | 'any'
startingDistrictId, startingDistrictName: canonical pair from the 77-district directory
updatedAt: server timestamp
```

Saving writes the whole document with `set()`, so a later save replaces every
previous filter. Rules restrict the document to its owner, validate the budget
range, the enum values, the canonical district pair, and a server `updatedAt`.

Recommendations combine the saved preferences, the published district catalog,
the traveler's visits, and district-centre distances. Already-visited districts
are excluded. Known budget/season mismatches are filtered out; districts whose
catalog entry does not yet have structured cost or season data remain visible
with a **Cost unknown** or **Season unknown** badge and rank below known
matches.

District records now accept optional structured fields:

```text
estimatedCostMin, estimatedCostMax: integers in NPR, both or neither
seasonTags: unique subset of spring, monsoon, summer, winter
```

The existing free-text `estimatedCost` and `bestSeason` fields remain for
display and legacy data. Administrators can set the structured values from the
district form, and `prepare-district-catalog.mjs` accepts them in review
datasets.

## Verification

The Flutter suite covers preference validation, the recommendation engine, the
planning form, and the recommendations screen. The Firestore rules suite covers
owner-only access, invalid replacements, canonical district pairs, and the new
district fields. Run the emulator suites as described in `README.md`. This
change requires the usual separate approval before any cloud rules deployment.
