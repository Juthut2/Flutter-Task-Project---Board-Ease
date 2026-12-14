# BoardEase — Whole-System Documentation

This document describes the implemented BoardEase system: its roles, screens,
data model, business rules, security model, configuration, migration state, and
verification steps. It reflects the code in this repository, not an aspirational
design.

- **App type:** Flutter (Android first), Material 3
- **Backend:** Firebase Authentication + Cloud Firestore
- **Media:** Cloudinary unsigned uploads
- **Address data:** PSGC API (`https://psgc.gitlab.io/api`)
- **Firebase project:** `board-ease`
- **Related docs:** [`README.md`](../README.md),
  [`docs/firestore_schema.md`](firestore_schema.md),
  [`scripts/migration/README.md`](../scripts/migration/README.md)

---

## 1. What the system does

BoardEase manages boarding houses for three roles:

| Role | Purpose |
| --- | --- |
| **Tenant** | Finds available rooms, reserves one, pays rent, reports repairs, reviews a completed rental. |
| **Owner** | Runs one or many boarding houses: rooms, reservations, tenants, payments, maintenance, finance. |
| **Admin** | Read-only platform monitoring across all owners, houses, people, payments, and reviews. |

Public registration creates only Tenant or Owner accounts. Admin accounts are
provisioned manually in Firebase.

---

## 2. Roles and permissions

### Tenant

- Register with email/password or continue with Google (Google accounts become
  tenants).
- Must verify the email before using the app; unverified accounts see the
  verification screen.
- Browse active boarding houses and their available rooms, with search,
  price/amenity filters, photos, and house policies.
- Reserve one room at a time per request, with a move-in date; may hold several
  active rentals in different houses.
- Submit proof of payment for a rental month; see verification or rejection with
  the owner's reason.
- Report maintenance issues with an optional photo and track status.
- Review a room and its house after a completed/approved rental.
- Edit name, phone, gender, birthday, and profile photo.
- Choose System / Light / Dark appearance.

### Owner

- Register with email/password; email must be verified.
- Complete a first-run onboarding for the first boarding house.
- Create and manage multiple boarding houses, each with its own address,
  policies, photos, and rooms.
- Add, edit, archive, and delete rooms (with Cloudinary photos, amenities, rent,
  deposit, capacity, and accepted payment methods).
- Review reservation requests: approve (transactional, marks the room occupied
  and assigns the tenant) or decline.
- Verify payments or reject them with a required reason (kept in history).
- Record cash received for a rental month.
- Triage maintenance requests: pending → in progress → resolved.
- View a tenant directory and per-tenant rental/payment/request details.
- Review finance per selected house or across all owned houses, including a
  six-month cash-vs-coverage chart.
- See dashboard counts for rooms, available rooms, occupied rooms, pending
  requests, overdue tenants, and collections.

### Admin

- Email/password sign-in only; no public Admin registration.
- Read-only dashboard with five tabs: Administration (overview), People,
  Properties, Payments, Reviews.
- `AdminService` exposes only read operations. The security rules allow Admin
  reads and deny Admin writes.
- Admin sees platform-wide data; it cannot approve payments, edit rooms, or
  change roles from the app.

### Role routing

`main.dart` initializes Firebase once. `app.dart` builds the provider tree and
`MaterialApp`. `AuthGate` watches `AuthProvider.status`:

| Auth state | Screen |
| --- | --- |
| Loading | Splash |
| Signed out | Login / Register |
| Unverified email | Verification screen |
| Authenticated, role `admin` | `AdminShell` |
| Authenticated, role `owner` | `OwnerShell` (or onboarding) |
| Authenticated, role `tenant` | `TenantShell` |

The role comes from `users/{uid}.role` in Firestore, never from client input.

---

## 3. Architecture

```text
main.dart
  └─ Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
      └─ BoardEaseApp (app.dart)
          ├─ MultiProvider
          │   ├─ ThemePreferences (secure-storage theme choice)
          │   ├─ AuthProvider (Firebase Auth + users/{uid} profile)
          │   ├─ Owner providers: RoomsProvider, ReservationsProvider,
          │   │  PaymentsProvider, MaintenanceProvider, TenantsProvider,
          │   │  BoardingHouseProvider, AdminProvider
          │   └─ Tenant providers: TenantRoomsProvider, TenantHousesProvider,
          │      TenantReservationsProvider, TenantPaymentsProvider,
          │      TenantMaintenanceProvider, ReviewsProvider
          └─ MaterialApp(theme, darkTheme, themeMode)
              └─ AuthGate → AdminShell | OwnerShell | TenantShell
```

### Layers

- **Models** (`lib/models/`): immutable data with `fromMap` / `toMap`.
- **Services** (`lib/services/`): Firebase, Cloudinary, PSGC, session, lockout,
  admin. Services convert Firebase errors into user-safe messages.
- **Providers** (`lib/providers/`): live Firestore subscriptions, loading/error
  state, and write orchestration. Tenant providers are proxy-bound to
  `AuthProvider` so they resubscribe when the signed-in tenant changes.
- **Screens** (`lib/screens/`): role shells and feature screens. Admin, Owner,
  and Tenant trees are separate.
- **Widgets** (`lib/widgets/`): shared cards, forms, empty/error/loading states,
  status chips, chart, dialogs.

### House context

Owner screens bind to one selected `houseId`. `RoomsProvider.watchHouse`,
reservations, payments, and maintenance queries all include the selected
`houseId`, so totals never mix houses. Finance can switch between one house and
"All houses".

Tenant screens do not need a house context: they browse active houses, then the
available rooms inside one house.

---

## 4. Data model

| Collection | Document ID | Key fields |
| --- | --- | --- |
| `users` | Firebase Auth UID | `name`, `email`, `phone`, `role` (`tenant`/`owner`/`admin`), `createdAt`, optional `gender`, `birthday`, `photoUrl` |
| `boardingHouses` | Auto-generated | `ownerId`, `houseId` (mirror), `name`, `description`, `contactPhone`, address fields, `photoUrl`, `rules`, `createdAt`, `setupComplete`, `archived`, migration metadata |
| `rooms` | Auto-generated | `ownerId`, `houseId`, `name`, `description`, rent, deposit, capacity, amenities, photos, address, accepted payment methods, `status`, `tenantId`, optional tenant snapshot fields, `createdAt` |
| `reservations` | Auto-generated | `roomId`, `houseId`, `ownerId`, `tenantId`, tenant snapshot, `status`, `moveInDate`, `createdAt` |
| `payments` | Auto-generated | `roomId`, `houseId`, `ownerId`, `tenantId`, `amount`, `month` (`yyyy-MM`), `method`, `paymentType`, move-in split fields, `proofUrl`, `status`, `verifiedAt`, `verifiedBy`, rejection reason/history, `createdAt` |
| `maintenance` | Auto-generated | `roomId`, `houseId`, `ownerId`, `tenantId`, `title`, `description`, `photoUrl`, `status`, `createdAt` |
| `reviews` | Deterministic ID | `tenantId`, `ownerId`, `houseId`, `roomId?`, `reservationId`, `stars`, `comment`, `createdAt`, `updatedAt` |

### Relationships

```text
users(owner) 1 ── N boardingHouses 1 ── N rooms
users(tenant) 1 ── N reservations ── 1 room
rooms 1 ── N payments
rooms 1 ── N maintenance
reservations 1 ── 0..N reviews (room review and house review)
```

Every room, reservation, payment, and maintenance document stores both
`ownerId` and `houseId`. `houseId` is always the boarding-house document ID,
never the owner's Auth UID.

### Status values

| Entity | Values |
| --- | --- |
| Room | `available`, `reserved`, `occupied` |
| Reservation | `pending`, `approved`, `declined`, `cancelled` |
| Payment | `pending`, `verified`, `rejected` |
| Maintenance | `pending`, `in_progress`, `resolved` |

The complete field-level schema and legacy compatibility notes are in
[`docs/firestore_schema.md`](firestore_schema.md).

---

## 5. Business flows

### 5.1 Registration and verification

1. A visitor registers as Tenant or Owner with email/password.
2. `users/{uid}` is created with the chosen role and `createdAt`.
3. Firebase sends a verification email. `AuthGate` blocks unverified accounts.
4. After verification, the profile role routes the user.

Google sign-in creates a Tenant profile when no profile exists. It never creates
an Owner or Admin.

### 5.2 Owner onboarding

1. An Owner with no completed boarding house sees onboarding.
2. The owner creates the first house: name, address, contact, rules, and photo.
3. `setupComplete` becomes `true` only after the required fields are saved.
4. A migrated legacy house with `setupComplete == false` is treated as
   incomplete even though the document exists. The owner finishes setup before
   using the dashboard.

### 5.3 Rooms

- Rooms belong to exactly one house and one owner.
- New rooms start `available` with no `tenantId`.
- Room photos are optional Cloudinary URLs.
- Accepted payment methods are stored per room/house policy.
- Deletion is limited to the owning owner in the rules; the UI prefers archive
  where the business flow expects history.

### 5.4 Reservations

1. A tenant opens an available room and chooses a move-in date (today or later).
2. A `pending` reservation is created with a tenant snapshot, so the owner does
   not need to read tenant account documents.
3. The owner approves or declines.
4. Approval runs in a Firestore transaction:
   - reservation → `approved`
   - room → `occupied`, `tenantId` = reservation tenant
5. Decline → `declined`; the tenant may cancel while pending → `cancelled`.

The transaction prevents two tenants from being assigned the same room.

### 5.5 Payments

- A tenant submits a payment for a rental month with an amount, method, and
  Cloudinary proof URL.
- Move-in payments follow the house policy and are split into rent/deposit parts
  when configured.
- The owner verifies (`verified`) or rejects (`rejected`) with a reason of at
  most 200 characters.
- A rejected payment stays in history and can be resubmitted.
- Cash received can be recorded directly by the owner for a rental month.
- Monthly coverage counts verified payments for the rental month. Cash received
  counts verified money received in the calendar month, including advances.
  These are different calculations by design; the chart shows both.

### 5.6 Maintenance

- A tenant assigned to a room creates a request with a title, description, and
  optional photo.
- Owner triage: `pending` → `in_progress` → `resolved`.
- Tenants can see their own request history and status.

### 5.7 Reviews

- Reviews are available only after a completed/approved rental.
- One room review and one house review per reservation/tenant target, enforced
  with a deterministic document ID.
- Stars are 1–5; comments are optional and capped at 500 characters.
- `ReviewEligibility` centralizes who may review what.

### 5.8 Finance

Per house or all houses:

- monthly rent coverage
- cash received
- expected move-in cash
- occupancy and overdue tenants
- six-month chart with:
  - **Cash received** — deep green in light mode, lifted green in dark mode
  - **Rent coverage** — dark grey in light mode, lifted grey in dark mode
  - legend, and tap tooltips showing month, series, amount, and currency

---

## 6. Multi-owner / multi-house model

- One Owner may own many houses.
- `boardingHouses/{houseId}` uses an auto-generated document ID.
- `ownerId` = owner Auth UID; `houseId` = house document ID.
- Every child record carries both IDs.
- Owner queries always filter by the selected `houseId`; finance "All houses"
  filters by `ownerId`.
- Tenants browse active houses, then rooms inside one house.
- Legacy house documents are archived (`archived: true`) and hidden from the app;
  they are not deleted.

Composite indexes in `firestore.indexes.json`:

| Collection | Fields |
| --- | --- |
| `reservations` | `ownerId`, `houseId` |
| `payments` | `ownerId`, `houseId` |
| `maintenance` | `ownerId`, `houseId` |
| `rooms` | `ownerId`, `houseId` |

Single-field `ownerId`, `houseId`, `tenantId`, and `status` queries are indexed
automatically by Firestore.

---

## 7. Security model

`firestore.rules` is deny-by-default: every unmatched path is denied.

### Rules summary

- **Users:** a signed-in user reads their own profile; Owners can read the tenant
  snapshots they need through records, not through tenant account documents;
  Admins can read all users. Registration may create only `tenant` or `owner`.
  Role is immutable after creation; no self-assigned Admin.
- **Boarding houses:** signed-in users can read active houses; the owning Owner
  writes their own house with an auto-ID (the ID must differ from the owner UID);
  Admins read all. Archived legacy houses stay readable only to their owner.
- **Rooms:** readable when available, by the tenant assigned to the room, by the
  owning Owner, or by an Admin. Writes require the owning Owner, a valid house,
  a non-empty `houseId` that differs from `ownerId`, and valid room fields.
  New rooms start available with no tenant.
- **Reservations:** a tenant creates a reservation only for an available room,
  for themselves, with a valid move-in date. The owning Owner decides.
  Approval updates the room in a transaction.
- **Payments:** a tenant creates a payment only for their assigned room and
  rental. Proof URLs must be HTTPS Cloudinary URLs. The owning Owner may change
  only the review fields/status; amounts, months, and ownership are immutable.
  Rejection reasons are capped at 200 characters.
- **Maintenance:** a tenant creates a request only for their assigned room. The
  owning Owner changes status only.
- **Reviews:** a tenant writes one review per eligible reservation target with a
  valid star count and comment length; the owning Owner and Admins can read.
- **Deletions:** account deletion and most document deletions are denied;
  the UI does not offer destructive actions that the rules would reject.

### Room-read change in this repository

The current local rules tighten room reads so an occupied room's tenant snapshot
is not exposed to unrelated tenants:

```rules
match /rooms/{roomId} {
  allow read: if signedIn()
    && (
      resource.data.get('status', '') == 'available'
      || resource.data.get('tenantId', '') == currentUid()
      || (isOwner() && resource.data.get('ownerId', '') == currentUid())
      || isAdmin()
    );
  // create / update / delete as defined in firestore.rules
}
```

Tenant room queries match this rule:

- `watchAvailableRooms()` filters `status == 'available'`
- `watchTenantRooms(tenantId)` filters `tenantId == currentUid`
- Owner queries filter `ownerId == currentUid` and `houseId`
- Admin tooling may use the unfiltered directory

### Other safeguards

- Passwords and tokens are never logged.
- Session lockout state is stored in `flutter_secure_storage`.
- 15-minute inactivity sign-out.
- 30-second lockout after 5 failed sign-in attempts.
- Cloudinary uploads are unsigned; only the cloud name and preset are stored.
- `google-services.json`, `GoogleService-Info.plist`, and signing keys are
  git-ignored.

### What has and has not been verified

- **Verified in this repository:** the rules file passes the local rule-intent
  tests, and `flutter analyze` and `flutter test` pass.
- **Not verified in this session:** deployment to the live project, live
  Firestore behavior, and physical-device UI. Rule intent tests are text
  assertions; they are not a substitute for an emulator or staging run.
- Do not weaken the rules to make a query work. Scope the query instead.

---

## 8. Configuration

### Firebase

- Project: `board-ease`
- `lib/firebase_options.dart` is generated by FlutterFire CLI and must not be
  edited by hand.
- `main.dart` is the only place that calls `Firebase.initializeApp`.
- Android needs `android/app/google-services.json` (git-ignored) and registered
  SHA-1 fingerprints for Google sign-in.
- Google sign-in also needs a web OAuth client in `google-services.json`
  (`client_type: 3`), or `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`.

### Cloudinary

`lib/core/constants.dart` holds the cloud name and unsigned preset
(`Board_Ease`). Uploads are limited to images, 5 MB, resized to a max dimension
of 1080 px at 70% quality before upload. Never add an API secret or API key.

### PSGC

Address pickers request regions, provinces, cities/municipalities, and
barangays. Metro Manila is synthesized because it has no province level in the
API. Address selection needs an internet connection.

---

## 9. Setup, run, and deploy

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Debug APK:

```bash
flutter build apk --debug
```

Deploy rules and indexes:

```bash
firebase deploy --only firestore:rules,firestore:indexes
```

Or paste `firestore.rules` into the Firebase Console rules editor and create the
indexes from `firestore.indexes.json`.

The Phase F.5 rules/indexes were deployed on 2026-12-12, but this working tree
contains newer local changes (scoped room reads and the `rooms` composite
index). Deploy them before validating tenant browsing against the live project.

---

## 10. Admin account: credentials, creation, and sign-in

There is **no Admin username or password stored in this repository**, and none
in Firestore. Firestore stores no passwords at all; Firebase Authentication does.
No Admin credential can be recovered from the code, and one must not be invented.

### Create an Admin

1. Open Firebase Console → project `board-ease` → **Authentication**.
2. Select **Users** → **Add user**.
3. Enter the Admin email and a strong password. The email is the username.
4. Copy the new user's **UID**.
5. Open **Firestore Database** → collection `users` → document with that exact
   UID (create it if missing).
6. Set these fields:

   | Field | Type | Value |
   | --- | --- | --- |
   | `name` | string | Admin display name |
   | `email` | string | same email as Authentication |
   | `phone` | string | contact number |
   | `role` | string | `admin` |
   | `createdAt` | timestamp | current time |

   Optional: `gender` (string), `birthday` (timestamp), `photoUrl` (string).
7. Save the document. The UID in the document path must equal the Auth UID.

### Sign in

1. Launch the app and choose the normal email/password sign-in.
2. Enter the Admin email and password.
3. Verify the email if Firebase requests it.
4. `AuthService` loads `users/{uid}`, sees `role == "admin"`, and `AuthGate`
   routes to `AdminShell`.
5. The Admin dashboard is read-only by design.

### Reset a forgotten password

Firebase Console → Authentication → Users → select the account →
**Reset password**, or use the app's password-reset flow.

### Why credentials are not included

- Storing an Admin password in the repo or Firestore would violate the project's
  security requirements and would be exposed to anyone with repository access.
- No Admin account is guaranteed to exist in the live project. Creating or
  resetting it requires access to the Firebase Console.
- If an Admin account already exists, use its known password or reset it there.

---

## 11. Theme and status colors

`lib/core/theme.dart` defines Material 3 `AppTheme.light` and `AppTheme.dark`
from a green seed with a warm amber secondary. The light theme is preserved;
the dark theme uses darker surfaces and lifted accents.

`lib/core/theme_preferences.dart` stores the choice:

- `system` (default) follows the device
- `light`
- `dark`

The Account → Appearance control uses three chips (`System`, `Light`, `Dark`)
inside a `Wrap`, so it fits narrow phones and large text. The preference is
persisted with `flutter_secure_storage` and restored at launch.

`lib/core/app_status_colors.dart` centralizes status and chart colors:

| Token | Light value | Meaning |
| --- | --- | --- |
| `pending` | `#B26A00` | Pending |
| `verified` | `#137A5B` | Verified |
| `rejected` | `#B3261E` | Rejected |
| `overdue` | `#B3261E` | Overdue |
| `inProgress` | `#2563EB` | In progress |
| `resolved` | `#137A5B` | Resolved |
| `neutral` | `#6B7280` | Cancelled / neutral |
| `cashLight` / `cashDark` | `#0E7C66` / `#75D4BA` | Cash received |
| `coverageLight` / `coverageDark` | `#51585A` / `#B7C0BE` | Rent coverage |
| `moveInLight` / `moveInDark` | `#6D28D9` / `#C4B5FD` | Move-in cash |

`StatusChip` derives readable foreground, tint, and border colors from these
tokens for both brightnesses.

---

## 12. Testing and quality gates

```bash
flutter pub get
flutter analyze
flutter test
```

Current state in this working tree:

- `flutter analyze`: no issues
- `flutter test`: 245 passing unit/widget tests

Coverage highlights:

- validators and helpers
- owner statistics, finance totals, overdue logic
- tenant rental resolution and multi-room rentals
- reservation, payment, rejection, cash, and maintenance flows
- review eligibility and review widgets
- theme persistence, contrast, status chips, and chart series
- role shells and narrow-width/large-text layouts
- Firestore rule intent (text assertions over `firestore.rules`)

Limitations:

- Rule-intent tests are not an emulator run.
- No physical-device or production verification was performed in this session.
- Charts and colors are verified by widget tests and contrast calculations, not
  by screenshots.

---

## 13. Migration status

### Phase 0

Converted the live `board-ease` data to the single-house-per-owner shape without
changing payment statuses, amounts, months, rooms, or tenant assignments.

### Phase F.5

Applied against the live project on 2026-12-12 UTC after a verified backup:

- Copied each legacy `boardingHouses/{ownerUid}` to an auto-ID house document.
- Archived the legacy document (`archived: true`, `migratedToHouseId`).
- Re-pointed rooms, reservations, payments, and maintenance to the new house ID.
- Preserved payment/room/reservation statuses, amounts, months, proofs, and
  tenant assignments.
- Idempotency re-plan: 0 remaining writes.
- Rules and indexes were deployed at that time.

One legacy payment has no `method`, and one verified legacy payment has no
`verifiedAt`/`verifiedBy`. Both were flagged rather than guessed. The full
record is in [`scripts/migration/README.md`](../scripts/migration/README.md).

---

## 14. Known limitations and manual follow-ups

1. **Deploy the current rules and indexes.** The local room-read change and the
   `rooms` composite index are newer than the last deployment.
2. **Create or reset the Admin account manually** in Firebase Console; no
   credential exists in the repo.
3. **Run a staging/emulator rules suite** before relying on the rules in
   production.
4. **Test on a physical Android device**, especially keyboard behavior in the
   payment rejection dialog, large text, and dark mode.
5. **Cloudinary and PSGC** require network access; offline behavior shows error
   states, not cached address data.
6. **Legacy archived houses** remain in Firestore for traceability and are
   hidden by the app.

---

## 15. File map

```text
lib/
  main.dart                     Firebase init + startup fallback
  app.dart                      Providers, theme mode, MaterialApp, AuthGate
  core/
    app_status_colors.dart      Status + chart palette
    theme.dart                  Material 3 light/dark themes
    theme_preferences.dart      Secure-storage System/Light/Dark choice
    constants.dart              Collections, limits, session/lockout
    helpers.dart                Dates, currency, month keys, formatting
    validators.dart             Form validation
    finance_stats.dart          Coverage, cash, overdue calculations
    owner_stats.dart            Dashboard aggregates
    tenant_rental.dart          Tenant rental resolution
    review_eligibility.dart     Who may review what
  models/                       Users, houses, rooms, reservations, payments,
                                maintenance, reviews, tenant snapshots
  providers/                    Auth, session, owner, tenant, admin state
  services/                     Firebase data, Cloudinary, PSGC, session,
                                lockout, admin reads
  screens/
    auth/                       Splash, login, register, verify, reset, gate
    admin/                      Read-only platform monitoring
    owner/                      Dashboard, houses, rooms, requests, payments,
                                tenants, finance, onboarding
    tenant/                     Browse, room detail, reserve, rental, payments,
                                maintenance, reviews
    shared/                     Account, profile, appearance
  widgets/                      Cards, forms, chart, chips, dialogs, states
firestore.rules                 Deny-by-default security rules
firestore.indexes.json          Composite indexes
docs/                           This document + Firestore schema
scripts/migration/              Phase 0 and Phase F.5 tooling and results
test/                           Unit and widget tests
```
