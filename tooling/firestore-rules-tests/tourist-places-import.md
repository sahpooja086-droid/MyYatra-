# MyYatra tourist Place catalog import

The [catalog](nepal-tourist-places.psv) uses district ID, category code, name, original short description, and an optional source key. The [importer](import-tourist-places.mjs) resolves each source key to a URL. The default source is the Government of Nepal's *Nepal Parichaya*, Table 11.2, printed pages 422–428. Other sources include Nepal Tourism Board destination guides, district administrations, and provincial tourism plans. Identifying a destination in a plan establishes its listing and district association. It does not establish visitor services, access, or operating conditions.

Codes map to the app's existing categories. `N` is Nature, `A` is Adventure, `C` is Culture, `H` is Historical, `F` is Food, and `R` is Religious/Spiritual. The current catalog includes no dedicated Food destinations.

Each ID is generated using the app's district-prefixed canonical name slug. Firestore receives only `name`, `districtId`, `category`, `description`, and a server `updatedAt` timestamp. Source references remain with the catalog. Images, coordinates, transport details, seasons, and creation dates are omitted. The existing Place contract does not support most of those fields, and the catalog includes no reviewed image licenses.

Run these from the repository root after installing the tooling dependencies.

```text
node tooling/firestore-rules-tests/import-tourist-places.mjs --validate
node tooling/firestore-rules-tests/import-tourist-places.mjs --firebase-cli
```

The first command validates offline and reports coverage and a review digest. The second performs a read-only dry run against `myyatra-8ebf0` using the signed-in Firebase CLI. Running without flags uses Application Default Credentials for the same read-only dry run.

The importer verifies existing district names and provinces, checks that the Place reference index is initialized, and checks existing Place counts. Applying creates each district's missing Places and updates its counter in one transaction. Canonical IDs and normalized names prevent repeat inserts. Existing Place data and timestamps are preserved. If a run stops after some districts are committed, the same approved input can be applied again.

After approval of the exact dataset, use authorized Application Default Credentials with access to the target project and pass the reviewed digest.

```text
node tooling/firestore-rules-tests/import-tourist-places.mjs --apply --approved-sha256=<reviewed-digest>
```

The Admin SDK uses IAM for the import. The app continues to use Firebase Auth and the deployed Firestore rules. A dry run after import should report zero inserts and matching counters. To test against the isolated local `demo-myyatra-place-crud-qa` project, use `--emulator` and supply the local Firestore emulator environment. The integration test provisions its own district catalog and requires a fresh emulator.
