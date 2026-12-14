# BoardEase

BoardEase is a Flutter boarding-house management app for multiple Owners and
Tenants. Each Owner can manage multiple boarding houses; Administrators have a
separate read-only platform-monitoring dashboard.

- **Platform:** Android first (minSdk 23), Material 3
- **Backend:** Firebase Authentication + Cloud Firestore
- **Images:** Cloudinary unsigned uploads
- **Addresses:** PSGC API (Philippine Standard Geographic Code)
- **Full system documentation:** [`docs/SYSTEM_DOCUMENTATION.md`](docs/SYSTEM_DOCUMENTATION.md)

---

## Features

### Owner

- Email/password sign-in with email verification and password reset
- Dashboard with occupancy, monthly collections, pending requests, and
  overdue-tenant shortcuts
- Room CRUD with photos, amenities, monthly rate, deposit, capacity, and
  PSGC-based address selection
- Reservation review: approve (room becomes occupied and is assigned to the
  tenant inside a Firestore transaction) or decline
- Payment verification and rejection with proof-of-payment preview
- Overdue tenant list for the current month
- Tenant directory and tenant detail (rental, payments, requests)
- Maintenance request triage with status updates
- Account screen with sign-out
- Multiple boarding houses with separate rooms, tenants, requests, and finance

### Tenant

- Public registration, email verification, password reset
- Continue with Google (new Google accounts are created as tenants)
- Editable profile with gender, birthday, and a Cloudinary profile photo
- Browse available rooms with search, price/amenity filters, and photo gallery
- Reserve a room with a move-in date
- Active rental summary with rent due and payment history
- Submit proof of payment for a month (Cloudinary image URL)
- Report maintenance issues with an optional photo
- Account screen with sign-out

### Cross-cutting

- Public Owner and Tenant registration; Admin accounts are provisioned
  separately through Firebase Console or a trusted Admin SDK process
- Role-based routing (`AdminShell`, `OwnerShell`, and `TenantShell`) using the
  Firestore profile role
- Live Firestore snapshots for rooms, reservations, payments, and maintenance
- Multi-house ownership: one Owner may run many boarding houses, and every
  room, reservation, payment, and maintenance document carries both `ownerId`
  and `houseId`
- System / Light / Dark appearance selection, persisted on the device with
  secure storage; system mode follows the OS setting
- 20-item "Load more" pagination on every long list
- Cached network images (`cached_network_image`) with placeholders and error
  fallbacks
- Animated success dialog with an icon fallback and no extra animation package
- Consistent loading, empty, and error states with retry actions
- Friendly SnackBar errors; no passwords or tokens are logged
- 15-minute inactivity sign-out
- 30-second lockout after 5 failed sign-in attempts

---

## Tech stack

| Area | Package |
| --- | --- |
| UI | `material_ui` (Material 3) |
| State | `provider` |
| Auth / data | `firebase_core`, `firebase_auth`, `cloud_firestore` |
| Google sign-in | `google_sign_in` |
| Media | `image_picker`, `flutter_image_compress`, `cached_network_image` |
| HTTP | `http` |
| Secure storage | `flutter_secure_storage` |
| Charts | `fl_chart` |
| Formatting | `intl` |

---

## Project structure

```text
lib/
  app.dart                 App widget, providers, theme, routing
  main.dart                Firebase init and startup error fallback
  core/                    Constants, theme, status colors, theme preference,
                           validators, helpers, stats, rental/review logic
  models/                  User, boarding house, room, reservation, payment,
                           maintenance, review, tenant snapshot
  providers/               Auth, session, rooms, reservations, payments,
                           maintenance, tenants, admin, tenant-scoped providers
  services/                Firebase, Cloudinary, PSGC, session, lockout, admin
  screens/
    auth/                  Splash, login, register, verification, reset
    admin/                 Read-only platform overview, people, properties,
                           payments, and reviews
    owner/                 Dashboard, houses, rooms, requests, tenants, finance
    tenant/                Browse, multi-room rental, payments, repairs, reviews
    shared/                Account, profile, role home
  widgets/                 Shared cards, forms, chart, states, dialogs
firestore.rules            Deny-by-default security rules
firestore.indexes.json     Owner/house composite indexes
docs/                      Schema and whole-system documentation
scripts/migration/         Phase 0 and Phase F.5 migration tooling
test/                      Unit and widget tests
```

---

## Getting started

### Prerequisites

- Flutter 3.50+ / Dart 3.14+
- Android SDK with minSdk 23
- A Firebase project and a Cloudinary account

### 1. Install dependencies

```bash
flutter pub get
```

### 2. Firebase

1. Create a Firebase project and add an Android app with the package id used
   by this project (`android/app/build.gradle.kts`).
2. Enable **Email/Password** and **Google** under Authentication → Sign-in
   method.
3. Create a Cloud Firestore database.
4. For Google Sign-In on Android, add your debug/release SHA-1 fingerprints in
   Firebase project settings and re-download `google-services.json`. The file
   must include a web OAuth client (`client_type: 3`). If it does not, add a
   web app in Firebase and download it again, or pass the web client ID with
   `--dart-define=GOOGLE_SERVER_CLIENT_ID=...apps.googleusercontent.com`.
5. Download `google-services.json` into `android/app/`. This file is
   git-ignored and must never be committed.
6. Generate `lib/firebase_options.dart` with the FlutterFire CLI. The file is
   committed for this project; **do not edit it by hand**.
7. Deploy the security rules and indexes:

   ```bash
   firebase deploy --only firestore:rules,firestore:indexes
   ```

   Or paste `firestore.rules` into the Firebase console rules editor and create
   the composite indexes listed in `firestore.indexes.json`.

   The repository currently contains local rule and index changes newer than the
   Phase F.5 deployment, including scoped room reads and the `rooms`
   `(ownerId, houseId)` composite index. Deploy them before testing tenant
   browsing against the live project.

### 3. Owner and Admin accounts

Owners and Tenants can register from the app. Owner registration does not need
Admin approval. Public registration cannot create Admin accounts.

Provision each Admin through Firebase Console or a trusted Admin SDK process:

1. Create the Admin's Authentication account.
2. Create the matching Firestore profile document:

   ```json
   {
      "name": "Admin Name",
      "email": "admin@example.com",
      "phone": "09171234567",
      "role": "admin",
     "createdAt": "<server timestamp>"
   }
   ```

   Path: `users/{uid}`.

The profile UID must match the Authentication UID. Do not assign the Admin role
through the client; Firestore rules prevent users from changing their own role.

Admins sign in through the same email/password screen as everyone else. After
authentication the app reads `users/{uid}.role` and routes an `admin` profile to
`AdminShell`. No Admin password is stored in the repository or in Firestore.
If the password is lost, reset it in Firebase Console → Authentication →
select the account → **Reset password**. If the profile document is missing or
its UID does not match, the account will not receive the Admin dashboard.

### 4. Cloudinary

Create an **unsigned** upload preset and set the cloud name and preset in
`lib/core/constants.dart`. Only the cloud name and unsigned preset are stored —
never an API secret or API key.

Uploads are limited to images, 5 MB, resized to a max dimension of 1080 px at
70% quality before upload.

### 5. PSGC addresses

Address pickers call `https://psgc.gitlab.io/api` for regions, provinces,
cities/municipalities, and barangays. Metro Manila is added as a synthetic
region because it has no province level in the PSGC API. An internet connection
is required for address selection.

---

## Data model

| Collection | Key fields |
| --- | --- |
| `users/{uid}` | `name`, `email`, `phone`, `role`, `createdAt`, optional `gender`, `birthday`, `photoUrl` |
| `boardingHouses/{id}` | `ownerId`, `houseId`, address, house rules, active/setup/archive state |
| `rooms/{id}` | `ownerId`, `houseId`, rent, capacity, payment methods, occupancy, address, photos |
| `reservations/{id}` | `roomId`, `houseId`, `ownerId`, `tenantId`, `moveInDate`, `status`, `createdAt` |
| `payments/{id}` | room/house/owner/tenant references, amount, rental month, type, move-in split, proof, status, review history |
| `maintenance/{id}` | room/house/owner/tenant references, issue details, photo, status, `createdAt` |
| `reviews/{id}` | deterministic tenant/house-or-room ID, reservation reference, stars, comment, timestamps |

Status values:

- Room: `available`, `reserved`, `occupied`
- Reservation: `pending`, `approved`, `declined`, `cancelled`
- Payment: `pending`, `verified`, `rejected`
- Maintenance: `pending`, `in_progress`, `resolved`

The app uses client-side filtering for search and status tabs over live
snapshots. Lists are paged in the UI in groups of 20 (`AppConstants.pageSize`).
`firestore.indexes.json` contains the owner/house composite indexes used for
reservations, payments, maintenance, and owner room queries.

---

## Security

`firestore.rules` is deny-by-default:

- Admins can read platform monitoring collections but cannot write platform
  records. Signed-in users can browse available houses and rooms; only the
  owning Owner can manage them.
- Occupied rooms embed a tenant snapshot. A room is readable only while it is
  available, by the tenant currently assigned to it, by its owning Owner, or by
  an Admin. Unrelated tenants cannot read another tenant's snapshot.
- Tenants can create reservations only for available rooms and only for
  themselves.
- Owners can approve or decline reservations only for their own rooms; the
  approval runs in a transaction so two tenants cannot book the same room.
- Payments and maintenance requests can be created only by the tenant assigned
  to that room.
- Owners can change only the `status` field on payments and maintenance.
- Owner and Tenant self-registration is allowed; Admin creation is restricted
  to trusted provisioning. Users cannot change their own roles.
- Account deletion and most document deletions are denied; room deletion is
  restricted to the owning Owner, and the UI prefers archiving.

Other safeguards:

- Passwords and tokens are never logged.
- Session lockout state is kept in `flutter_secure_storage`.
- Inactivity sign-out after 15 minutes.
- 30-second sign-in lockout after 5 failed attempts.
- Uploaded proof and maintenance photos must be HTTPS Cloudinary URLs.

---

## Theme and appearance

The app uses a Material 3 light and dark theme built from the BoardEase green
seed with a warm amber secondary accent. Tenants and Owners can choose
**System**, **Light**, or **Dark** on the Account → Appearance section. The
choice is stored in `flutter_secure_storage` through `ThemePreferences`, is
restored on launch, and defaults to `ThemeMode.system`. Status colors are
centralized in `AppStatusColors` so chips stay legible in both themes:

| Status | Color |
| --- | --- |
| Pending | Amber `#B26A00` |
| Verified | Green `#137A5B` |
| Rejected | Red `#B3261E` |
| Overdue | Red `#B3261E` |
| In progress | Blue `#2563EB` |
| Resolved | Green `#137A5B` |

The finance chart uses a deep green for **Cash received** and a dark grey for
**Rent coverage** in the light theme, with lifted variants in the dark theme.
Both series have a visible legend and tap tooltips that show the month, series
name, amount, and currency. Only presentation colors changed; the collection
calculations are untouched.

---

## Migration status

The live `board-ease` project was migrated in two stages:

- **Phase 0** converted the single-house-per-owner records to the house-document
  shape.
- **Phase F.5** copied each legacy `boardingHouses/{ownerUid}` document to an
  auto-ID house document, re-pointed rooms, reservations, payments, and
  maintenance to it, and archived the legacy document without deleting it.

Payment amounts, months, statuses, proof images, reservation statuses, room
statuses, tenant assignments, and user roles were preserved. The detailed
scripts, checks, and results are in
[`scripts/migration/README.md`](scripts/migration/README.md). Do not run the
migration again unless you have a fresh verified backup and a reviewed plan.

---

## Running and testing

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Build a debug APK:

```bash
flutter build apk --debug
```

The test suite covers validators/helpers, owner statistics, tenant rental
resolution, maintenance status rules, theme persistence and contrast, chart
series, Firestore rule intent, and the role shells at narrow widths. It
currently has 245 passing tests.

---

## Troubleshooting

- **App shows the startup error screen:** Firebase failed to initialize. Check
  `google-services.json`, `lib/firebase_options.dart`, and the package id.
- **Address lists are empty:** the PSGC API needs an internet connection; retry
  from the error view.
- **Image upload fails:** confirm the Cloudinary preset is unsigned and allows
  the `Board_Ease` upload preset name used in `constants.dart`.
- **Owner sees no data:** confirm the owner's `users/{uid}` document exists and
  has `role == "owner"`.
- **Tenant cannot reserve:** the room must still be `available`, and the tenant
  must have a verified email.
- **Google sign-in fails with a configuration error:** confirm Google is
  enabled in Firebase Authentication, the app's SHA-1 is registered, and
  `google-services.json` contains a web OAuth client. See the Firebase setup
  step above.

---

## Notes

- `google-services.json`, `GoogleService-Info.plist`, `.env` files, and signing
  keys are git-ignored.
- No secrets are hardcoded in the repository.
- `lib/firebase_options.dart` is generated configuration and should not be
  edited manually.
