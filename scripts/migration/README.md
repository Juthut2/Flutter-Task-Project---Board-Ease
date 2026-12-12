# BoardEase Firestore backup and migration tooling

This folder contains the privileged Firestore backup, inventory, migration, verification, and restore tooling for the single-owner to multi-house conversion.

**Phase 0 was executed against the live `board-ease` project on 2026-12-09 UTC.**
No new Firestore security rules were deployed in this phase.

---

## Safety model

- The scripts use the Firebase Admin SDK from a secure local environment, never from the Flutter client.
- `migrate.js` is a dry run unless `--apply` is supplied.
- `migrate.js --apply` refuses to run without a verified backup created by `backup.js`.
- The migration only adds fields. It does not delete collections, documents, or existing fields.
- Payment `status`, `amount`, `month`, proof image, verification fields, reservation status, room status, tenant assignments, and user roles are not rewritten.
- A second apply is a no-op; the scripts verify this with an idempotency re-plan.
- `restore.js` never deletes documents that are absent from the backup. Use `--merge` to keep fields added after the backup.

---

## Credential setup

The Firestore Admin SDK requires Application Default Credentials or a service-account certificate. It rejects arbitrary custom credential objects.

### Option A — temporary local ADC from the Firebase CLI login

```powershell
cd scripts/migration
npm install
npm run credential:create
```

This writes a temporary `authorized_user` credential to `.local/authorized-user.json`. It is gitignored, contains a refresh token, and is removed with:

```powershell
npm run credential:remove
```

The Firebase CLI must already be logged in (`firebase login`).

### Option B — service account key

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = "C:\path\to\service-account.json"
```

Never commit a service account key. The repository `.gitignore` excludes common key filenames.

`FIREBASE_PROJECT_ID` defaults to `board-ease`.

---

## Commands

Run all commands from `scripts/migration`.

| Command | Purpose |
| --- | --- |
| `npm run inspect` | Read-only schema, counts, owners, payment totals, and migration plan |
| `npm run backup` | Full JSON Firestore backup plus auth metadata and full auth export |
| `npm run migrate:dry` | Plan the migration and write a report; no writes |
| `npm run migrate:apply` | Apply the plan; requires a verified backup |
| `npm run migrate:multi:dry` | Plan the Phase F.5 multi-house conversion; no writes |
| `npm run migrate:multi:apply` | Copy legacy houses to auto-ID docs and re-point records; requires a verified backup |
| `npm run verify` | Compare current data to the latest backup and check houseId coverage |
| `npm run restore:dry -- --from backups/<timestamp>` | Validate a backup without writing |
| `npm run restore:apply -- --from backups/<timestamp>` | Restore selected documents from a backup |
| `npm run credential:remove` | Delete the temporary local ADC file |

Useful flags:

- `--backup <directory>` selects a specific backup for apply/verify.
- `--allow-partial` applies records whose ownership is safe when other records have errors. Review the report first.
- `restore.js --only rooms,payments` limits a restore.
- `restore.js --merge` keeps fields that were added after the backup.

Reports are written to `reports/` and backups to `backups/`. Both are gitignored.

---

## Firestore schema before migration

The live project contained these root collections:

### `users/{uid}`

| Field | Type |
| --- | --- |
| `name` | string |
| `email` | string |
| `phone` | string |
| `role` | string: `owner` or `tenant` |
| `createdAt` | timestamp |
| `gender` | string or null |
| `birthday` | timestamp or null |
| `photoUrl` | string or null |

### `rooms/{roomId}`

| Field | Type |
| --- | --- |
| `ownerId` | string |
| `name`, `description`, `rules` | string |
| `monthlyRate` | number |
| `deposit` | number (legacy absolute amount) |
| `capacity` | number |
| `amenities`, `photos` | array of strings |
| `status` | string: `available`, `reserved`, `occupied` |
| `province`, `city`, `barangay`, `street` | string |
| `tenantId` | string or null |
| `paymentMethods` | map: `gcash`, `bank`, `cash` |
| `createdAt` | timestamp |

`paymentMethods` shape:

- `gcash`: `enabled`, `accountName`, `mobileNumber`, `qrUrl`
- `bank`: `enabled`, `bankName`, `accountName`, `accountNumber`, `instructions`
- `cash`: `enabled`, `instructions`

### `reservations/{reservationId}`

`roomId`, `tenantId`, `status` (`pending`, `approved`, `declined`, `cancelled`), `moveInDate` (timestamp), `createdAt` (timestamp).

### `payments/{paymentId}`

`roomId`, `tenantId`, `amount`, `month` (`yyyy-MM`), `proofUrl` (string or null), `status` (`pending`, `verified`, `rejected`), `createdAt`.

The current app also writes `method`, `verifiedAt`, and `verifiedBy`. Older payments may not have them.

### `maintenance/{requestId}`

`roomId`, `tenantId`, `title`, `description`, `photoUrl`, `status` (`pending`, `in_progress`, `resolved`), `createdAt`. The live project had no maintenance documents.

---

## Migration changes

### `boardingHouses/{houseId}`

The existing owner UID is the document ID and the `houseId`.

Created fields: `ownerId`, `name`, `description`, `contactPhone`, `province`, `city`, `barangay`, `street`, `photoUrl`, `rules`, `createdAt`, `setupComplete`, `migrationVersion`, and `migration` metadata.

Defaults written for owner review:

- `rules.advanceMonths`: 1
- `rules.depositMonths`: derived from legacy room deposits when confident, otherwise 1
- `rules.dueDay`: 5
- `rules.graceDays`: 3
- `rules.lateFee`: 0
- `rules.policyNote`: empty
- `setupComplete`: `false`
- `migration.needsReview`: `true`

### All migrated records

- `houseId` is derived from the referenced room's `ownerId`.
- `migrationVersion`: 1.
- Reservation, payment, and maintenance documents receive `tenantName`, `tenantPhone`, and `tenantPhotoUrl` snapshots when the tenant user document exists.
- Occupied rooms also receive those snapshots.
- Existing snapshots are never overwritten.

### Rooms and legacy deposits

The original `deposit` field is kept unchanged. Each room also receives:

- `legacyDeposit`
- `legacyDepositSource: "rooms.deposit"`
- `legacyDepositPreservedAt`
- `legacyDepositMonths` when the amount maps cleanly to a whole month count
- `depositNeedsReview: true` when it does not map cleanly

A legacy deposit maps cleanly when `deposit / monthlyRate` is an integer from 0 to 3 within 2%. The house gets that month count only when every legacy room maps to the same count. Otherwise the house uses the default of 1 month and is flagged for owner review. Tenant agreements are not changed.

### Payment type

The legacy app only submitted monthly rent (the tenant chose a rent month and the amount was prefilled from the monthly rate). The migration sets:

- `legacyPayment: true`
- `paymentType: "monthly"` and `paymentTypeSource: "legacy_monthly_rental_flow"`

only when the month is valid, the room rate exists, and the amount is positive and no more than 105% of one month's rent.

Other legacy payments receive `paymentTypeNeedsReview: true` and a reason instead of a guessed type. Payment statuses are never changed.

### Users and Auth

- Firebase Authentication accounts are not modified.
- `users/{uid}` documents and roles are not modified.
- No tenants are moved between owners.

---

## Live migration result

- Project: `board-ease`
- Owner UID: `L0NtY5…SSF3` (masked; the full value is in the local reports and backup)
- Backup: `backups/2026-12-09T18-20-22-498Z/`
  - 7 Firestore documents verified
  - 3 Auth account metadata records
  - Full Auth export with password hashes (sensitive; local only)
- Collections after migration:
  - `users`: 3 (1 owner, 2 tenants)
  - `rooms`: 2 (1 available, 1 occupied)
  - `reservations`: 1 (approved)
  - `payments`: 1 (verified, ₱2,000 total)
  - `maintenance`: 0
  - `boardingHouses`: 1
- Legacy room deposits: ₱3,500 total; both rooms map to 1 month, so `depositMonths` is confident.
- Legacy deposits are preserved on both rooms.
- Missing references: none.
- Payment statuses and totals match the pre-migration backup.
- Before/after, coverage, backup comparison, and idempotency checks all pass.
- A second `migrate:apply` performed 0 writes.

### Results of the review flags

- The house name is blank and must be entered by the owner.
- The house street is blank because the legacy rooms have different streets. Province, city, and barangay were captured. The owner must confirm the actual address.
- Advance, due day, grace period, and late fee use defaults and need owner confirmation.
- `setupComplete` is `false`; Phase B onboarding must not skip this migrated house.
- One legacy payment has no `method`. It was not guessed.
- One verified legacy payment has no `verifiedAt` or `verifiedBy`. Its status was preserved and it was flagged, not repaired.

---

## Phase F.5 — multi-house conversion

`migrate-multi-house.js` converts the single-house-per-owner data created by Phase 0 into the multi-house schema used by the app:

- `boardingHouses/{legacyOwnerUid}` is **copied** to a new auto-generated document. The copy keeps the same owner, name, address, photo, policies, and setup status.
- The legacy document is **archived**, not deleted: it receives `archived: true`, `migratedToHouseId`, and `updatedAt`.
- Rooms and their reservations, payments, and maintenance requests are re-pointed to the new house ID.
- `ownerId` is stamped on every room, reservation, payment, and maintenance record.
- Missing `houseId` values are resolved through the referenced room's owner.
- A legacy owner with no rooms still has their house copied.
- Payment `status`, `amount`, `month`, proof image, verification fields, reservation status, room status, tenant assignments, and user roles are never changed.
- A second apply is a no-op; the script reports idempotency from a re-plan.

```powershell
cd scripts/migration
npm run migrate:multi:dry
npm run migrate:multi:apply -- --backup backups/<timestamp>
```

Apply refuses to run unless a verified backup created by `npm run backup` matches the project and the live document count of every collection, including `boardingHouses`. Run the backup immediately before applying and pass its directory. Review `reports/multi-house-dry-run-*.json` before applying, then review `reports/multi-house-apply-*.json` for counts, preservation checks, idempotency, and review flags.

### Phase F.5 result

Applied against the live `board-ease` project on 2026-12-12 UTC after a fresh verified backup:

- Backup: `backups/2026-12-12T01-46-13-854Z/` — 8 Firestore documents and 3 Auth accounts.
- Legacy house `L0NtY5…SSF3` archived with `archived: true` and `migratedToHouseId`.
- New auto-ID house `Vi451z…9V4m` created with `migrationVersion: 2`.
- 2 rooms, 1 reservation, and 1 payment re-pointed to the new house and stamped with `ownerId`.
- 0 errors, 0 warnings; 6 of 6 writes succeeded.
- Preservation checks passed: ₱2,000 payment total, payment/room/reservation statuses, and ₱3,500 legacy deposits were unchanged.
- Idempotency re-plan: 0 remaining writes.
- Rules and indexes deployed with `firebase deploy --only firestore:rules,firestore:indexes`; the composite indexes were still building immediately after deployment.

**The Phase F.5 security rules were published on 2026-12-12 after the migration report was accepted.** Legacy documents with `archived: true` stay readable only to their owner; the app hides them.

---

## Backup and restore

The backup is a JSON export with Firestore value types encoded for exact restoration (timestamps, geopoints, references, bytes). The full Auth export is separate and contains password hashes.

`restore.js` was validated in dry-run against the live backup (7 documents readable). It:

- refuses to restore across projects;
- defaults to dry run;
- replaces selected documents by default, or merges with `--merge`;
- does not delete documents that are absent from the backup;
- does not modify Auth accounts.

Native Firestore managed backups were not used because `gcloud` is unavailable and managed backup creation requires additional billing/IAM setup.

---

## Notes for Phase A and later

1. The Phase F.5 rules and indexes were deployed on 2026-12-12. Do not roll back to rules that lack the `boardingHouses` match block.
2. Phase B must treat `boardingHouses/{uid}` as incomplete when `setupComplete == false`, even though the document exists.
3. Owner queries must scope to the selected `houseId` and the signed-in `ownerId`, never the owner UID as a house ID.
4. Keep both `deposit` and `legacyDeposit` until the owner confirms the new house policy.
5. New reservations, payments, and maintenance writes must include `houseId` and tenant snapshots.
6. The temporary local credential should be removed with `npm run credential:remove` once migration work is finished.
7. Deploy `firestore.indexes.json` with the rules (`firebase deploy --only firestore:indexes`) so the owner `ownerId` + `houseId` lists have their composite indexes.
