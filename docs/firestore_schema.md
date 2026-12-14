# BoardEase Firestore schema

This document describes the Phase F.5 multi-house schema. Phase 0 migrated the
live `board-ease` project to a single-house-per-owner shape; the Phase F.5
migration (`scripts/migration/migrate-multi-house.js`) converts that data to the
multi-house shape without changing existing payment statuses, amounts, months,
rooms, or tenant assignments.

## Ownership model

- One owner may have many boarding houses.
- `boardingHouses/{houseId}` uses an **auto-generated** Firestore document ID.
  The ID is never the owner's Auth UID.
- `ownerId` stores the owner's Firebase Auth UID. `houseId` mirrors the document
  ID for convenience and for records that embed it.
- Every room, reservation, payment, and maintenance document stores the house
  document ID in `houseId` and the owner UID in `ownerId`.
- Owner screens bind to one selected `houseId`, so totals and queues never mix
  houses. Tenants browse active houses and then the available rooms inside one
  house.
- Owners must not read tenant account documents. They display tenant details
  from the snapshot fields stored on their own records.

## Collections

### `users/{uid}`

| Field | Type | Notes |
| --- | --- | --- |
| `name` | string | |
| `email` | string | |
| `phone` | string | |
| `role` | string | `owner` or `tenant`; never publicly registerable as `admin` |
| `createdAt` | timestamp | |
| `gender` | string or null | `male`, `female`, `prefer_not_to_say` |
| `birthday` | timestamp or null | |
| `photoUrl` | string or null | Cloudinary URL |

Users can read and update only their own document. Role, email, and `createdAt`
are immutable after creation. Owners rely on snapshots for tenant display and do
not query this collection.

### `boardingHouses/{houseId}`

`houseId` is the auto-generated document ID; `ownerId` is the owner's Auth UID.

| Field | Type | Notes |
| --- | --- | --- |
| `houseId` | string | Mirrors the document ID |
| `ownerId` | string | Owner Auth UID |
| `name` | string | Required once setup is complete |
| `description` | string | |
| `contactPhone` | string | |
| `province` | string | |
| `city` | string | |
| `barangay` | string | |
| `street` | string | |
| `photoUrl` | string or null | Cloudinary URL |
| `houseRules` | map | House policy, see below |
| `rules` | map | Legacy mirror of `houseRules`; both are written by the app |
| `createdAt` | timestamp | |
| `updatedAt` | timestamp | |
| `setupComplete` | bool | `false` for a migrated house awaiting owner review |
| `isActive` | bool | Inactive houses are hidden from tenants |
| `archived` | bool | Set on the legacy owner-UID document after migration |
| `migratedToHouseId` | string | New auto-ID house that replaced an archived document |
| `migration` | map | Opaque Phase 0/F.5 audit metadata; preserved by normal owner edits |
| `migrationVersion` | int | Migration schema version |
| `needsReview` | bool or null | Optional top-level review flag used by older migrated documents |
| `reviewReasons` | list or null | Optional top-level review reasons used by older migrated documents |

Client-created or client-updated houses must set `setupComplete: true`, write a
non-empty name, contact phone, province, city, barangay, and street, and keep
`createdAt` unchanged. The owner onboarding form enforces the same requirements
before saving. When a migrated house is edited, the app round-trips
`migration`, `migrationVersion`, `needsReview`, and `reviewReasons`, and the
rules reject any change to those metadata fields.

`houseRules` fields and limits:

| Field | Type | Default | Limit |
| --- | --- | --- | --- |
| `advanceMonths` | int | `1` | 0–3 |
| `depositMonths` | int | `1` | 0–3 |
| `dueDay` | int | `5` | 1–28 |
| `graceDays` | int | `3` | 0–15 |
| `lateFee` | number | `0` | `>= 0` |
| `policyNote` | string | empty | max 500 characters |

Move-in cost:

```text
(advanceMonths * monthlyRate) + (depositMonths * monthlyRate)
```

The helper is `HouseRules.moveInCost()` and `BoardingHouse.moveInCost()`.

### `rooms/{roomId}`

| Field | Type | Notes |
| --- | --- | --- |
| `ownerId` | string | Owner UID |
| `houseId` | string | House document ID; must not equal `ownerId` |
| `name`, `description`, `rules` | string | |
| `monthlyRate` | number | Greater than zero |
| `deposit` | number | Legacy absolute deposit; preserved by migration |
| `legacyDeposit` | number | Present after Phase 0 migration |
| `legacyDepositMonths` | int | Present when the legacy amount mapped cleanly |
| `capacity` | int | |
| `amenities`, `photos` | array of strings | |
| `status` | string | `available`, `reserved`, `occupied` |
| `province`, `city`, `barangay`, `street` | string | |
| `tenantId` | string or null | Null when available |
| `tenantName` | string | Snapshot |
| `tenantPhone` | string | Snapshot |
| `tenantPhotoUrl` | string or null | Snapshot |
| `paymentMethods` | map | `gcash`, `bank`, `cash` |
| `createdAt` | timestamp | |
| `updatedAt` | timestamp | |

A room must reference a house owned by the same owner. Legacy rooms without a
`houseId` are read as belonging to their `ownerId` (`Room.effectiveHouseId`)
until the migration re-points them.

`paymentMethods` shape:

- `gcash`: `enabled`, `accountName`, `mobileNumber`, `qrUrl`
- `bank`: `enabled`, `bankName`, `accountName`, `accountNumber`, `instructions`
- `cash`: `enabled`, `instructions`

### `reservations/{reservationId}`

| Field | Type |
| --- | --- |
| `roomId` | string |
| `houseId` | string |
| `ownerId` | string |
| `tenantId` | string |
| `tenantName` | string snapshot |
| `tenantPhone` | string snapshot |
| `tenantPhotoUrl` | string or null snapshot |
| `status` | `pending`, `approved`, `declined`, `cancelled` |
| `moveInDate` | timestamp |
| `createdAt` | timestamp |

### `payments/{paymentId}`

| Field | Type | Notes |
| --- | --- | --- |
| `roomId` | string | |
| `houseId` | string | |
| `ownerId` | string | |
| `tenantId` | string | |
| `tenantName`, `tenantPhone` | string snapshots | |
| `tenantPhotoUrl` | string or null snapshot | |
| `amount` | number | Positive |
| `month` | string | `yyyy-MM` |
| `method` | string | `gcash`, `bank`, `cash`, `online` |
| `proofUrl` | string or null | Cloudinary; null for cash |
| `status` | string | `pending`, `verified`, `rejected` |
| `paymentType` | string | `monthly` or `move_in`; legacy rows may omit it and are read as `monthly` |
| `paymentTypeNeedsReview` | bool | Legacy amount was ambiguous; excluded from collections |
| `legacyPayment` | bool | Set by Phase 0 |
| `createdAt` | timestamp | |
| `verifiedAt` | timestamp | Only when verified |
| `verifiedBy` | string | Only when verified; reviewer UID |

Migration never changed a payment status or amount. A tenant can create only a
pending payment for the room they currently occupy. Only the owner of the
payment's house can verify or reject it. Move-in payments are excluded from
monthly collections.

### `maintenance/{requestId}`

| Field | Type |
| --- | --- |
| `roomId` | string |
| `houseId` | string |
| `ownerId` | string |
| `tenantId` | string |
| `tenantName`, `tenantPhone` | string snapshots |
| `tenantPhotoUrl` | string or null snapshot |
| `title`, `description` | string |
| `photoUrl` | string or null Cloudinary URL |
| `status` | `pending`, `in_progress`, `resolved` |
| `createdAt` | timestamp |

## Rules summary

The rules in `firestore.rules` are deny-by-default:

- `boardingHouses`: signed-in read so tenants can browse the public directory;
  only the owner named by `ownerId` can create or update a house. New houses
  must have a generated document ID different from the owner UID. The app hides
  incomplete or inactive houses client-side. Delete is denied.
- `rooms`: readable while the room is `available`, by the tenant currently
  assigned to it, by its owning owner, or by an admin. Only the owner can write,
  and the referenced house must belong to that owner. A pre-migration room whose
  `houseId` is still the owner UID can be edited by that owner until the Phase
  F.5 migration runs; new rooms must use a separate house document ID. Delete is
  allowed only for the owning owner and their own house.
- `reservations`, `payments`, `maintenance`: owner access is scoped to records
  whose `ownerId` (or legacy owner-and-house UID) matches the signed-in owner
  and whose house is still theirs. Tenants can read and update their own
  pending records only.
- Tenant-created records force `tenantId == auth.uid`, take `houseId` and
  `ownerId` from the referenced room, and start in a pending/non-verified state.
- Payment verification is status-only and records the reviewer.
- Users can read and update only their own account document. Role and email are
  immutable. Self-registration may create `owner` or `tenant`, never `admin`.

## Owner query isolation

- Owner streams query `where('ownerId', isEqualTo: <ownerUid>)` **and**
  `where('houseId', isEqualTo: <selectedHouseId>)` for rooms, reservations,
  payments, and maintenance requests.
- The two equality filters match the security rules and are backed by
  `firestore.indexes.json`. Deploy them with
  `firebase deploy --only firestore:indexes` before or with the rules.
- The selected house is held by `BoardingHouseProvider`; switching houses
  re-subscribes every owner stream.
- Results are sorted client-side; the equality filters still need the composite
  indexes declared in `firestore.indexes.json`.
- The owner tenant directory is derived from the `tenantId`, `tenantName`,
  `tenantPhone`, and `tenantPhotoUrl` fields on the owner's rooms. The app never
  queries `users` for owner screens.
- Reservation, payment, and maintenance cards fall back to the tenant snapshot
  stored on each record, so former tenants still display without an account
  read.

`firestore.indexes.json` declares the `ownerId` + `houseId` composite indexes for
`rooms`, `reservations`, `payments`, and `maintenance`. Deploy them before the
owner screens run against the new rules:

```powershell
firebase deploy --only firestore:indexes
```

If index creation is still running, owner lists show the normal error state and
the Retry action; no data is affected.

## Tenant browsing and writes

- Tenants browse active, complete, non-archived houses through
  `TenantHousesProvider` and then the available rooms inside one house.
- Tenant reservation, payment, and maintenance writes send the room's
  effective `houseId`, the room's `ownerId`, and the tenant snapshot
  (`tenantName`, `tenantPhone`, `tenantPhotoUrl`).
- Approving a reservation copies the reservation's tenant snapshot onto the
  room before marking it occupied.
- Payments carry `paymentType`: `monthly` for rent, `move_in` for the
  advance-plus-deposit move-in cost from the house rules.

## Legacy migration notes

- The legacy single-house document ID is the owner UID. Phase F.5 copies it to a
  new auto-ID document and then sets `archived: true` and `migratedToHouseId` on
  the legacy document instead of deleting it.
- Rooms and their records are re-pointed to the new auto-ID house.
- Existing rooms keep both `deposit` and `legacyDeposit` until the owner
  confirms the house deposit policy.
- A migrated house keeps `setupComplete: false` and its review flags under
  `migration`; onboarding must not skip it.
- The migration is idempotent and requires a verified backup before it writes.
  See `scripts/migration/README.md`.
