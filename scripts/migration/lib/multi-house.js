import { FieldValue, Timestamp } from 'firebase-admin/firestore';

import { asNumber, asString, round2 } from './data.js';

const SERVER_TIMESTAMP = Object.freeze({ __serverTimestamp: true });
const CURRENT_MIGRATION_VERSION = 2;

function materialize(value) {
  if (value === SERVER_TIMESTAMP) return FieldValue.serverTimestamp();
  if (value instanceof Timestamp) return value;
  if (Array.isArray(value)) return value.map(materialize);
  if (value && typeof value === 'object') {
    const result = {};
    for (const [key, item] of Object.entries(value)) {
      result[key] = materialize(item);
    }
    return result;
  }
  return value;
}

function defaultRules(rooms) {
  const mapped = rooms
    .map((room) => {
      const rate = asNumber(room.data.monthlyRate);
      const deposit = asNumber(room.data.deposit);
      if (rate <= 0) return null;
      const months = Math.round(deposit / rate);
      return months >= 0 && months <= 3 && Math.abs(deposit / rate - months) <= 0.02
        ? months
        : null;
    })
    .filter((value) => value !== null);
  const unique = [...new Set(mapped)];
  return {
    advanceMonths: 1,
    depositMonths: unique.length === 1 ? unique[0] : 1,
    dueDay: 5,
    graceDays: 3,
    lateFee: 0,
    policyNote: '',
  };
}

function seedHouse(ownerId, rooms, ownerUser, migratedFromLegacy) {
  const address = rooms.find(
    (room) =>
      asString(room.data.province) &&
      asString(room.data.city) &&
      asString(room.data.barangay) &&
      asString(room.data.street),
  );
  return {
    ownerId,
    name: '',
    description: '',
    contactPhone: asString(ownerUser?.data.phone),
    province: asString(address?.data.province),
    city: asString(address?.data.city),
    barangay: asString(address?.data.barangay),
    street: asString(address?.data.street),
    photoUrl: null,
    houseRules: defaultRules(rooms),
    rules: defaultRules(rooms),
    createdAt: ownerUser?.data.createdAt ?? SERVER_TIMESTAMP,
    updatedAt: SERVER_TIMESTAMP,
    setupComplete: false,
    isActive: true,
    migrationVersion: CURRENT_MIGRATION_VERSION,
    migration: {
      source: migratedFromLegacy ? 'legacy_house_document' : 'legacy_rooms',
      migratedAt: SERVER_TIMESTAMP,
      needsReview: true,
      reviewReasons: [
        'house_details_need_owner_confirmation',
        'advance_due_day_grace_days_and_late_fee_use_defaults',
      ],
    },
  };
}

function copyLegacyHouse(legacy, houseId, ownerId, rooms) {
  const data = { ...legacy.data };
  delete data.migratedToHouseId;
  delete data.archived;
  const rules =
    (data.houseRules && typeof data.houseRules === 'object'
      ? data.houseRules
      : null) ??
    (data.rules && typeof data.rules === 'object' ? data.rules : null) ??
    defaultRules(rooms);
  return {
    ...data,
    houseId,
    ownerId,
    houseRules: rules,
    rules,
    createdAt: data.createdAt ?? SERVER_TIMESTAMP,
    updatedAt: SERVER_TIMESTAMP,
    isActive: data.isActive !== false,
    setupComplete: data.setupComplete === true,
    migrationVersion: CURRENT_MIGRATION_VERSION,
    migration: {
      ...(data.migration && typeof data.migration === 'object'
        ? data.migration
        : {}),
      source: 'legacy_house_document',
      migratedAt: SERVER_TIMESTAMP,
      copiedFromHouseId: legacy.id,
    },
  };
}

/**
 * Build a focused, idempotent Phase F.5 plan.
 *
 * - A legacy house document whose ID equals its owner UID is copied to a new
 *   auto-generated house document and then archived, never deleted.
 * - Rooms and records are re-pointed to the auto-generated house ID.
 * - ownerId is stamped on rooms, reservations, payments, and maintenance.
 * - Rooms already using an auto-generated house are preserved.
 */
export function buildMultiHousePlan(db, dataset) {
  const issues = [];
  const creates = [];
  const updates = [];
  const houses = dataset.docs.boardingHouses || [];
  const housesById = new Map(houses.map((house) => [house.id, house]));
  const rooms = dataset.docs.rooms || [];
  const ownerIds = [
    ...new Set([
      ...rooms.map((room) => asString(room.data.ownerId)).filter(Boolean),
      // Legacy single-house documents used the owner UID as the document ID,
      // so include them even when the owner has no rooms yet.
      ...houses
        .filter(
          (house) =>
            !asString(house.data.ownerId) ||
            asString(house.data.ownerId) === house.id,
        )
        .map((house) => asString(house.data.ownerId) || house.id),
    ]),
  ].sort();
  const ownerPlans = [];

  for (const ownerId of ownerIds) {
    const ownerRooms = rooms.filter(
      (room) => asString(room.data.ownerId) === ownerId,
    );
    const legacy = housesById.get(ownerId);
    const archivedTargetId = asString(legacy?.data.migratedToHouseId);
    const autoHouses = houses.filter(
      (house) =>
        house.id !== ownerId &&
        asString(house.data.ownerId) === ownerId &&
        house.data.archived !== true,
    );
    const needsLegacyTarget =
      ownerRooms.length === 0
        ? Boolean(legacy && legacy.data.archived !== true && !archivedTargetId)
        : ownerRooms.some((room) => {
            const houseId = asString(room.data.houseId);
            return !houseId || houseId === ownerId;
          });

    let targetId = '';
    let targetSource = '';
    let createData = null;

    if (!needsLegacyTarget) {
      for (const room of ownerRooms) {
        targetId = targetId || asString(room.data.houseId);
      }
      if (!targetId) {
        targetId = archivedTargetId || (autoHouses[0]?.id ?? '');
      }
      targetSource = 'existing_auto_house';
    } else if (archivedTargetId && housesById.has(archivedTargetId)) {
      targetId = archivedTargetId;
      targetSource = 'already_migrated';
    } else if (autoHouses.length === 1) {
      targetId = autoHouses[0].id;
      targetSource = 'existing_auto_house';
    } else if (autoHouses.length > 1) {
      const complete = autoHouses.find(
        (house) => house.data.setupComplete === true,
      );
      const chosen = complete ?? autoHouses[0];
      targetId = chosen.id;
      targetSource = 'existing_auto_house_multiple_review';
      issues.push({
        severity: 'warning',
        code: 'multiple_auto_generated_houses',
        collection: 'boardingHouses',
        path: `boardingHouses/${chosen.id}`,
        message:
          'More than one auto-generated house exists for this owner. The legacy house was mapped to the first complete house; review duplicates manually.',
        details: { ownerId, houseIds: autoHouses.map((house) => house.id) },
      });
    } else {
      const reference = db.collection('boardingHouses').doc();
      targetId = reference.id;
      targetSource = legacy ? 'copied_from_legacy' : 'created_from_rooms';
      createData = legacy
        ? copyLegacyHouse(legacy, targetId, ownerId, ownerRooms)
        : seedHouse(
            ownerId,
            ownerRooms,
            dataset.usersById.get(ownerId),
            false,
          );
      createData.houseId = targetId;
      creates.push({
        path: reference.path,
        data: createData,
        ownerId,
        source: targetSource,
      });
    }

    if (legacy && legacy.data.archived !== true) {
      updates.push({
        path: legacy.path,
        collection: 'boardingHouses',
        updates: {
          archived: true,
          migratedToHouseId: targetId,
          houseId: legacy.id,
          ownerId,
          updatedAt: SERVER_TIMESTAMP,
        },
        reason: 'archive_legacy_house',
      });
    } else if (legacy?.data.archived === true && !archivedTargetId) {
      issues.push({
        severity: 'error',
        code: 'archived_legacy_house_without_target',
        collection: 'boardingHouses',
        path: legacy.path,
        message:
          'Legacy house is archived but has no migratedToHouseId. Review before applying.',
      });
    }

    ownerPlans.push({
      ownerId,
      roomCount: ownerRooms.length,
      targetId,
      targetSource,
      legacyHouseId: legacy && legacy.id !== targetId ? legacy.id : null,
      created: createData !== null,
    });
  }

  const ownerTargets = new Map(
    ownerPlans.map((owner) => [owner.ownerId, owner.targetId]),
  );

  for (const room of rooms) {
    const ownerId = asString(room.data.ownerId);
    if (!ownerId) continue;
    const currentHouseId = asString(room.data.houseId);
    const targetId =
      currentHouseId && currentHouseId !== ownerId
        ? currentHouseId
        : ownerTargets.get(ownerId);
    if (!targetId) continue;

    if (currentHouseId && currentHouseId !== ownerId) {
      const house = housesById.get(currentHouseId);
      if (!house) {
        issues.push({
          severity: 'warning',
          code: 'room_house_missing',
          collection: 'rooms',
          path: room.path,
          message:
            'Room points to a house document that does not exist. It is left in place for review.',
          details: { houseId: currentHouseId },
        });
      } else if (asString(house.data.ownerId) !== ownerId) {
        issues.push({
          severity: 'error',
          code: 'room_house_owner_mismatch',
          collection: 'rooms',
          path: room.path,
          message: 'Room points to a house owned by a different owner.',
          details: { houseId: currentHouseId, ownerId },
        });
        continue;
      }
    }

    const changes = {};
    if (currentHouseId !== targetId) changes.houseId = targetId;
    if (asString(room.data.ownerId) !== ownerId) changes.ownerId = ownerId;
    if (Object.keys(changes).length > 0) {
      updates.push({
        path: room.path,
        collection: 'rooms',
        updates: changes,
        reason: 'link_room_to_house',
      });
    }
  }

  for (const collection of ['reservations', 'payments', 'maintenance']) {
    for (const doc of dataset.docs[collection] || []) {
      const room = dataset.roomsById.get(asString(doc.data.roomId));
      if (!room) {
        issues.push({
          severity: 'warning',
          code: `${collection}_room_missing`,
          collection,
          path: doc.path,
          message: 'Record references a missing room and is left untouched.',
        });
        continue;
      }
      const ownerId = asString(room.data.ownerId);
      if (!ownerId) continue;
      const targetId =
        asString(room.data.houseId) && asString(room.data.houseId) !== ownerId
          ? asString(room.data.houseId)
          : ownerTargets.get(ownerId);
      if (!targetId) continue;

      const changes = {};
      if (asString(doc.data.houseId) !== targetId) changes.houseId = targetId;
      if (asString(doc.data.ownerId) !== ownerId) changes.ownerId = ownerId;
      if (Object.keys(changes).length > 0) {
        updates.push({
          path: doc.path,
          collection,
          updates: changes,
          reason: 'scope_record_to_house',
        });
      }
    }
  }

  const paymentTotal = (dataset.docs.payments || []).reduce(
    (sum, payment) => sum + asNumber(payment.data.amount),
    0,
  );

  return {
    ownerPlans,
    creates,
    updates,
    issues,
    totals: {
      owners: ownerPlans.length,
      housesToCreate: creates.length,
      housesToArchive: updates.filter(
        (update) => update.reason === 'archive_legacy_house',
      ).length,
      roomsToUpdate: updates.filter((update) => update.collection === 'rooms')
        .length,
      reservationsToUpdate: updates.filter(
        (update) => update.collection === 'reservations',
      ).length,
      paymentsToUpdate: updates.filter(
        (update) => update.collection === 'payments',
      ).length,
      maintenanceToUpdate: updates.filter(
        (update) => update.collection === 'maintenance',
      ).length,
      errors: issues.filter((issue) => issue.severity === 'error').length,
      warnings: issues.filter((issue) => issue.severity === 'warning').length,
    },
    paymentTotal: round2(paymentTotal),
  };
}

export function serializableMultiHousePlan(plan) {
  return {
    ownerPlans: plan.ownerPlans,
    creates: plan.creates.map((create) => ({
      path: create.path,
      ownerId: create.ownerId,
      source: create.source,
    })),
    updates: plan.updates,
    issues: plan.issues,
    totals: plan.totals,
    paymentTotal: plan.paymentTotal,
  };
}

export async function applyMultiHousePlan(db, plan, { batchSize = 400 } = {}) {
  const operations = [
    ...plan.creates.map((create) => ({
      type: 'create',
      path: create.path,
      data: materialize(create.data),
      collection: 'boardingHouses',
    })),
    ...plan.updates.map((update) => ({
      type: 'update',
      path: update.path,
      data: materialize(update.updates),
      collection: update.collection,
    })),
  ];

  const result = { attempted: operations.length, written: 0, failed: [] };
  for (let start = 0; start < operations.length; start += batchSize) {
    const chunk = operations.slice(start, start + batchSize);
    const batch = db.batch();
    for (const operation of chunk) {
      const ref = db.doc(operation.path);
      if (operation.type === 'create') {
        batch.create(ref, operation.data);
      } else {
        batch.set(ref, operation.data, { merge: true });
      }
    }
    try {
      await batch.commit();
      result.written += chunk.length;
    } catch {
      for (const operation of chunk) {
        try {
          const ref = db.doc(operation.path);
          if (operation.type === 'create') {
            await ref.create(operation.data);
          } else {
            await ref.set(operation.data, { merge: true });
          }
          result.written += 1;
        } catch (error) {
          result.failed.push({
            path: operation.path,
            collection: operation.collection,
            message: error instanceof Error ? error.message : String(error),
          });
        }
      }
    }
  }
  return result;
}
