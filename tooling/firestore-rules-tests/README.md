# Firestore rules tests (local emulator only)

These tests load the repository's `firestore.rules` into the Firestore Emulator
and use simulated unauthenticated, normal-user, and `admin: true` identities.
They do not connect to the production Firestore project and do not change rules
or account claims.

From this directory, install the test-only packages:

```powershell
npm install
```

Then run the suite under the Firestore Emulator:

```powershell
npx firebase-tools emulators:exec --config ..\..\firebase.json --only firestore --project demo-myyatra "npm test"
```

The account profile rules also constrain the editable age range, occupation,
travel companions, and recommendation profile update timestamp. Owner-only
profile deletion is required by the client deletion flow. Storage rules limit
photo access to `users/{uid}/photos/**`. Run the Storage rule tests with the
Storage Emulator:

```powershell
npx firebase-tools emulators:exec --config ..\..\firebase.json --only storage --project demo-myyatra "npm run test:storage"
```

The tests cover public reads, authenticated reads, admin reads, non-admin and
unauthenticated write denial, admin create/update/delete with persisted-result
checks, canonical district/province validation, duplicate canonical names,
required and bounded descriptions, experience category validation, unknown
fields, district identity changes, and legacy/malformed delete protection.
They also cover public place reads, admin place CRUD, unauthorized place
mutations, canonical place IDs, canonical district references, required place
fields, optional HTTPS image URLs, prohibited extra fields, and immutable place
identity.

Place documents use `places/{districtId}--{normalized-place-name}` IDs and the
fields `name`, `category`, `districtId`, `description`, `updatedAt`, and
optional `imageUrl`. Name/category/description limits are validated in Flutter
and in rules. Place rules verify that the referenced district document itself
has canonical ID, name, and province data. Categories use the same six labels
as the app. The Flutter Manage Places list uses the named demo Firestore
instance when debug emulator mode is
enabled and its local Firestore endpoint is verified. Manage Places uses local
preview data outside that mode. Add, Edit, and Delete require a separate debug
opt-in, matching loaded rules, an initialized index, and administrator access.

### District deletion and Place references

District deletion requires an initialized reference index and a zero Place
count for the district. Rules enforce that each Place creation or deletion
changes the count atomically for that specific Place. A Place update keeps its
district identity and can remove the optional `imageUrl` field.

On a fresh, isolated demo emulator running the current rules, initialize the
index before exercising District Delete. The same initializer can account for
pre-existing Places in an isolated copy, including references to IDs whose
district records are missing. Run it before other privileged data writers.
It records counts and a readiness marker in one transaction and leaves Place
and district records intact. Until initialization, district deletion is blocked
and district creation, editing, and listing still work.

```powershell
$env:GCLOUD_PROJECT = 'demo-myyatra'
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080'
npm --prefix tooling/firestore-rules-tests run setup:place-index
```

The CLI project ID is a `demo-` ID and the emulator is local. Do not replace it
with the production project ID when running rules tests.

## Full demo Auth + Firestore Emulator CRUD

The app's emulator mode initializes a separately named Firebase app with the
`demo-myyatra` project options, probes both local emulator ports, and configures
Auth and Firestore emulators before rendering the app. Login, token checks,
district reads, and mutations all use that named app. Android's default app
from `google-services.json` is not used by the emulator path. The default
runtime remains preview-only.

Install the test packages once (Node.js 22 or newer is required by
`firebase-admin`; Firebase CLI also requires JDK 21 or newer):

```powershell
npm install --prefix tooling/firestore-rules-tests
```

The persistent startup script below selects Java 21 or newer automatically,
including Android Studio's bundled JDK. If you run Firebase CLI directly and
your default Java is older than 21, select the bundled JDK in that PowerShell
session:

```powershell
$javaHome = 'C:\Program Files\Android\Android Studio1\jbr'
$env:JAVA_HOME = $javaHome
$env:PATH = "$javaHome\bin;$env:PATH"
```

### Start the persistent local demo

From the project root, start the emulators in one PowerShell window:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tooling\firestore-rules-tests\start-demo-emulators.ps1
```

The startup script uses `demo-myyatra`, Auth on port 9099, Storage on 9199, and Firestore on
8080. It imports the newest snapshot from `%LOCALAPPDATA%\MyYatra\demo-myyatra`
after checking that it contains both Auth and Firestore data. On a clean shutdown, it exports Auth
accounts and claims, Firestore districts and places, and the Place reference
index to a new snapshot folder. Stop with Ctrl+C once and wait until export
finishes. If you already have a complete Firebase export, supply its path with
`-ImportFrom` on your first run. The source snapshot stays intact.
Keep the emulator window open and wait for **All emulators ready**, with Auth
on `127.0.0.1:9099` and Firestore on `127.0.0.1:8080`, before starting Flutter.

On a new demo with no saved accounts, choose two emulator-only passwords by
entering them at hidden PowerShell prompts. Run these commands in a second
PowerShell window from the project root:

```powershell
$env:GCLOUD_PROJECT = 'demo-myyatra'
$env:FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099'
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080'
$env:MYYATRA_EMULATOR_ADMIN_EMAIL = 'admin@myyatra.test'
$env:MYYATRA_EMULATOR_USER_EMAIL = 'traveler@myyatra.test'
try {
  $adminSecret = Read-Host 'Local administrator password' -AsSecureString
  $userSecret = Read-Host 'Local traveler password' -AsSecureString
  $env:MYYATRA_EMULATOR_ADMIN_PASSWORD = [PSCredential]::new('local-admin', $adminSecret).GetNetworkCredential().Password
  $env:MYYATRA_EMULATOR_USER_PASSWORD = [PSCredential]::new('local-traveler', $userSecret).GetNetworkCredential().Password
  npm.cmd --prefix tooling/firestore-rules-tests run setup:auth-emulator
} finally {
  Remove-Item Env:MYYATRA_EMULATOR_ADMIN_PASSWORD,Env:MYYATRA_EMULATOR_USER_PASSWORD -ErrorAction SilentlyContinue
}
```

The provisioner creates missing accounts only. It preserves passwords, claims,
and enabled states for existing accounts, and stops if an existing account has
an unexpected role or is disabled. Restarts with imported data need no account
setup. For a brand-new demo, initialize the Place reference index once using
`setup:place-index` before testing district deletion or Place mutations.

### Run MyYatra on the Android emulator

```powershell
flutter run -d emulator-5554 --debug --no-pub --dart-define=MYYATRA_ENABLE_EMULATOR_DISTRICT_CRUD=true --dart-define=MYYATRA_ENABLE_EMULATOR_PLACE_CRUD=true --dart-define=MYYATRA_FIRESTORE_EMULATOR_HOST=10.0.2.2
```

In Android Studio, save the same three `--dart-define` arguments in the
Flutter run configuration's **Additional run args** field. Select this
configuration for each local run. On branches that default to cloud Firebase
for Android debug builds, these flags select the local emulators. The
**Local Firebase Emulator · demo-myyatra** banner confirms emulator login.
If either emulator port cannot
be reached, the app shows which endpoint failed. Remove only the Place flag
to use preview-only Place actions with the same local accounts.

### Automated emulator acceptance

Stop the persistent emulator and wait for its export to complete before
running acceptance tests. The acceptance command starts a disposable demo
with no imported data because the rules suite clears Firestore test data.
Use the hidden password prompts above, replacing the
`npm.cmd ... run setup:auth-emulator` line inside the `try` block with:

```powershell
firebase emulators:exec --project demo-myyatra --only auth,firestore "npm --prefix tooling/firestore-rules-tests run test:all"
```

The Auth + Firestore test verifies both accounts, administrator claims,
district CRUD, snapshot updates, and write denials.

### Manual Place CRUD in the demo emulator

After the reference index has been initialized on the approved demo instance,
launch with the Place CRUD opt-in shown above. Sign in as the local
administrator. Add a Place, edit
its description and clear its image URL, and verify the live list reflects the
changes. Confirm the referenced district cannot be deleted while the Place
exists, then delete the Place and verify that the district can be deleted.

If rules or the index cannot be verified, Manage Places offers previews.
Restart the app after initializing the index so the administrator check can
enable the write controls.

The automated Place Auth + Firestore test requires a fresh isolated project
`demo-myyatra-place-crud-qa` with Auth on `127.0.0.1:19099` and Firestore on
`127.0.0.1:18082`. Set `GCLOUD_PROJECT`, `FIREBASE_AUTH_EMULATOR_HOST`, and
`FIRESTORE_EMULATOR_HOST` to those values, initialize its index using
`setup:place-index`, then run `node --test --test-isolation=none
tooling/firestore-rules-tests/place-auth-firestore.integration.test.mjs` from
the project root.
