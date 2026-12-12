import {
  DocumentReference,
  FieldValue,
  GeoPoint,
  Timestamp,
} from 'firebase-admin/firestore';

import {
  asNumber,
  asString,
  findReferenceIssues,
  isTimestamp,
  round2,
} from './data.js';

const MIGRATION_VERSION = 1;
const SERVER_TIMESTAMP = Object.freeze({ __serverTimestamp: true });
const PAYMENT_MONTH_PATTERN = /^\d{4}-(0[1-9]|1[0-2])$/;

function hasField(data, field) {
  return Object.prototype.hasOwnProperty.call(data, field);
}

function setIfMissing(updates, data, field, value) {
  if (!hasField(data, field)) updates[field] = value;
}

function setMissingOrEmpty(updates, data, field, value) {
  if (!hasField(data, field) || !asString(data[field])) {
    updates[field] = value;
  }
}

function uniqueNonEmpty(values) {
  return [...new Set(values.map(asString).filter(Boolean))];
}

function analyzeDeposits(rooms) {
  const rows = rooms.map((room) => {
    const rate = asNumber(room.data.monthlyRate);
    const rawDeposit = room.data.deposit;
    const deposit =
      typeof rawDeposit === 'number' && Number.isFinite(rawDeposit)
        ? rawDeposit
        : null;

    if (rate <= 0) {
      return {
        roomId: room.id,
        path: room.path,
        monthlyRate: rate,
        deposit,
        ratio: null,
        nearestMonths: null,
        mapped: false,
        reason: 'monthly_rate_missing',
      };
    }

    if (deposit === null) {
      return {
        roomId: room.id,
        path: room.path,
        monthlyRate: rate,
        deposit: null,
        ratio: null,
        nearestMonths: null,
        mapped: false,
        reason: 'deposit_missing_or_not_numeric',
      };
    }

    const ratio = deposit / rate;
    const nearest = Math.round(ratio);
    const mapped =
      nearest >= 0 && nearest <= 3 && Math.abs(ratio - nearest) <= 0.02;

    return {
      roomId: room.id,
      path: room.path,
      monthlyRate: rate,
      deposit,
      ratio: Math.round(ratio * 10000) / 10000,
      nearestMonths: nearest,
      mapped,
      reason: mapped
        ? 'maps_to_whole_month_count'
        : nearest > 3
          ? 'deposit_exceeds_three_months'
          : 'deposit_is_not_a_whole_month_count',
    };
  });

  if (rows.length === 0) {
    return {
      months: 1,
      confident: false,
      reason: 'no_legacy_rooms',
      rows,
    };
  }

  const unmapped = rows.filter((row) => !row.mapped);
  const mappedMonths = new Set(
    rows.filter((row) => row.mapped).map((row) => row.nearestMonths),
  );

  if (unmapped.length > 0) {
    return {
      months: 1,
      confident: false,
      reason: 'one_or_more_legacy_deposits_do_not_map_cleanly',
      rows,
    };
  }

  if (mappedMonths.size !== 1) {
    return {
      months: 1,
      confident: false,
      reason: 'legacy_rooms_use_different_deposit_month_counts',
      rows,
    };
  }

  return {
    months: [...mappedMonths][0],
    confident: true,
    reason: 'all_legacy_deposits_map_to_the_same_whole_month_count',
    rows,
  };
}

function deriveAddress(rooms) {
  const withAddress = rooms.filter((room) =>
    ['province', 'city', 'barangay', 'street'].some((field) =>
      asString(room.data[field]),
    ),
  );

  if (withAddress.length === 0) {
    return {
      province: '',
      city: '',
      barangay: '',
      street: '',
      complete: false,
      reason: 'no_legacy_address',
    };
  }

  const provinces = uniqueNonEmpty(
    withAddress.map((room) => room.data.province),
  );
  const cities = uniqueNonEmpty(withAddress.map((room) => room.data.city));
  const barangays = uniqueNonEmpty(
    withAddress.map((room) => room.data.barangay),
  );
  const streets = uniqueNonEmpty(withAddress.map((room) => room.data.street));

  if (provinces.length > 1 || cities.length > 1 || barangays.length > 1) {
    return {
      province: provinces[0] || '',
      city: cities[0] || '',
      barangay: barangays[0] || '',
      street: '',
      complete: false,
      reason: 'legacy_rooms_have_different_addresses',
    };
  }

  const street = streets.length === 1 ? streets[0] : '';
  const complete = Boolean(
    provinces[0] && cities[0] && barangays[0] && street,
  );

  return {
    province: provinces[0] || '',
    city: cities[0] || '',
    barangay: barangays[0] || '',
    street,
    complete,
    reason: complete
      ? 'shared_legacy_address'
      : streets.length > 1
        ? 'legacy_rooms_have_different_streets'
        : 'legacy_address_is_incomplete',
  };
}

function planTenantSnapshots(updates, data, tenantUser) {
  if (!tenantUser) return;
  setIfMissing(updates, data, 'tenantName', asString(tenantUser.data.name));
  setIfMissing(updates, data, 'tenantPhone', asString(tenantUser.data.phone));
  setIfMissing(
    updates,
    data,
    'tenantPhotoUrl',
    asString(tenantUser.data.photoUrl) || null,
  );
}

function planPaymentFields(updates, payment, room) {
  setIfMissing(updates, payment, 'legacyPayment', true);

  if (
    hasField(payment, 'paymentType') ||
    hasField(payment, 'paymentTypeNeedsReview')
  ) {
    return;
  }

  const month = asString(payment.month);
  const amount = asNumber(payment.amount);
  const monthlyRate = room ? asNumber(room.data.monthlyRate) : 0;

  if (!PAYMENT_MONTH_PATTERN.test(month)) {
    updates.paymentTypeNeedsReview = true;
    updates.paymentTypeReviewReason =
      'legacy_payment_month_is_missing_or_invalid';
    return;
  }

  if (monthlyRate <= 0) {
    updates.paymentTypeNeedsReview = true;
    updates.paymentTypeReviewReason = 'room_monthly_rate_unavailable';
    return;
  }

  if (amount <= 0) {
    updates.paymentTypeNeedsReview = true;
    updates.paymentTypeReviewReason = 'legacy_payment_amount_is_not_positive';
    return;
  }

  if (amount > monthlyRate * 1.05) {
    updates.paymentTypeNeedsReview = true;
    updates.paymentTypeReviewReason =
      'legacy_payment_amount_exceeds_one_month_rent';
    return;
  }

  updates.paymentType = 'monthly';
  updates.paymentTypeSource = 'legacy_monthly_rental_flow';
}

function planRoom(room, ownerAnalysis, usersById) {
  const updates = {};
  const ownerId = asString(room.data.ownerId);
  const tenantId = asString(room.data.tenantId);

  if (ownerId) {
    setMissingOrEmpty(updates, room.data, 'houseId', ownerId);
  }

  const depositRow = ownerAnalysis.deposit.rows.find(
    (row) => row.roomId === room.id,
  );
  const depositUncertain =
    !ownerAnalysis.deposit.confident || !depositRow?.mapped;

  if (!hasField(room.data, 'legacyDeposit')) {
    if (depositRow && depositRow.deposit !== null) {
      updates.legacyDeposit = depositRow.deposit;
      updates.legacyDepositSource = 'rooms.deposit';
      updates.legacyDepositPreservedAt = SERVER_TIMESTAMP;
    }
  }

  if (depositRow?.mapped) {
    setIfMissing(
      updates,
      room.data,
      'legacyDepositMonths',
      depositRow.nearestMonths,
    );
  }

  if (depositUncertain) {
    setIfMissing(updates, room.data, 'depositNeedsReview', true);
  }

  if (tenantId) {
    planTenantSnapshots(updates, room.data, usersById.get(tenantId));
  }

  setIfMissing(updates, room.data, 'migrationVersion', MIGRATION_VERSION);
  return updates;
}

function planRecord(collection, doc, dataset) {
  const updates = {};
  const roomId = asString(doc.data.roomId);
  const room = dataset.roomsById.get(roomId);
  const ownerId = room ? asString(room.data.ownerId) : '';
  const tenantId = asString(doc.data.tenantId);

  if (room && ownerId) {
    setMissingOrEmpty(updates, doc.data, 'houseId', ownerId);
  }

  if (tenantId) {
    planTenantSnapshots(updates, doc.data, dataset.usersById.get(tenantId));
  }

  if (collection === 'payments') {
    planPaymentFields(updates, doc.data, room);
  }

  setIfMissing(updates, doc.data, 'migrationVersion', MIGRATION_VERSION);
  return updates;
}

function buildHousePlan(ownerId, ownerRooms, ownerUser, existingHouse) {
  const deposit = analyzeDeposits(ownerRooms);
  const address = deriveAddress(ownerRooms);
  const reviewReasons = [];

  if (!ownerUser) {
    reviewReasons.push('owner_users_document_missing');
  }
  reviewReasons.push('house_name_needs_owner_input');
  if (!address.complete) reviewReasons.push(`address_${address.reason}`);
  if (!deposit.confident) reviewReasons.push(`deposit_${deposit.reason}`);
  reviewReasons.push(
    'advance_due_day_grace_days_and_late_fee_use_defaults_pending_owner_confirmation',
  );

  const data = {
    ownerId,
    name: '',
    description: '',
    contactPhone: asString(ownerUser?.data.phone),
    province: address.province,
    city: address.city,
    barangay: address.barangay,
    street: address.street,
    photoUrl: null,
    rules: {
      advanceMonths: 1,
      depositMonths: deposit.months,
      dueDay: 5,
      graceDays: 3,
      lateFee: 0,
      policyNote: '',
    },
    createdAt: isTimestamp(ownerUser?.data.createdAt)
      ? ownerUser.data.createdAt
      : SERVER_TIMESTAMP,
    setupComplete: false,
    migrationVersion: MIGRATION_VERSION,
    migration: {
      source: 'phase0',
      migratedAt: SERVER_TIMESTAMP,
      needsReview: true,
      reviewReasons,
      depositMonthsConfident: deposit.confident,
      depositRuleSource: deposit.confident
        ? 'legacy_room_deposits'
        : 'default_pending_owner_review',
      legacyRoomCount: ownerRooms.length,
    },
  };

  return {
    ownerId,
    roomCount: ownerRooms.length,
    path: `boardingHouses/${ownerId}`,
    action: existingHouse ? 'exists' : 'create',
    data: existingHouse ? null : data,
    deposit,
    address,
    reviewReasons,
    existingOwnerId: existingHouse
      ? asString(existingHouse.data.ownerId)
      : null,
  };
}

export function buildPlan(dataset) {
  const issues = findReferenceIssues(dataset);
  const rooms = dataset.docs.rooms || [];
  const ownerIds = [
    ...new Set(rooms.map((room) => asString(room.data.ownerId)).filter(Boolean)),
  ].sort();

  const ownerPlans = ownerIds.map((ownerId) => {
    const ownerRooms = rooms.filter(
      (room) => asString(room.data.ownerId) === ownerId,
    );
    const ownerUser = dataset.usersById.get(ownerId);
    const existingHouse = (dataset.docs.boardingHouses || []).find(
      (house) => house.id === ownerId,
    );
    const house = buildHousePlan(
      ownerId,
      ownerRooms,
      ownerUser,
      existingHouse,
    );

    if (existingHouse && house.existingOwnerId !== ownerId) {
      issues.push({
        severity: 'error',
        code: 'boarding_house_owner_mismatch',
        collection: 'boardingHouses',
        path: house.path,
        message:
          'Existing boarding house ownerId does not match its document ID.',
        details: { existingOwnerId: house.existingOwnerId, ownerId },
      });
    }

    if (!existingHouse) {
      issues.push({
        severity: 'warning',
        code: 'boarding_house_created_from_migration',
        collection: 'boardingHouses',
        path: house.path,
        message:
          'A boarding house document will be created with defaults and flags pending owner confirmation.',
        details: { reviewReasons: house.reviewReasons },
      });
    } else if (!depositIsConfident(house)) {
      issues.push({
        severity: 'warning',
        code: 'deposit_needs_review',
        collection: 'boardingHouses',
        path: house.path,
        message:
          'Existing house document found. Deposit policy needs owner review even though it will not be modified.',
      });
    }

    return house;
  });

  const ownerPlanById = new Map(
    ownerPlans.map((owner) => [owner.ownerId, owner]),
  );

  const updates = {
    rooms: [],
    reservations: [],
    payments: [],
    maintenance: [],
  };

  for (const room of rooms) {
    const ownerId = asString(room.data.ownerId);
    if (!ownerId) continue;
    if (
      hasField(room.data, 'houseId') &&
      asString(room.data.houseId) &&
      asString(room.data.houseId) !== ownerId
    ) {
      continue;
    }

    const owner = ownerPlanById.get(ownerId);
    if (!owner) continue;
    const changes = planRoom(room, owner, dataset.usersById);

    if (Object.keys(changes).length > 0) {
      updates.rooms.push({
        path: room.path,
        id: room.id,
        fields: Object.keys(changes).sort(),
        updates: changes,
      });
    }

    const depositRow = owner.deposit.rows.find((row) => row.roomId === room.id);
    if (depositRow && depositRow.deposit === null) {
      issues.push({
        severity: 'warning',
        code: 'room_deposit_missing_or_not_numeric',
        collection: 'rooms',
        path: room.path,
        message:
          'Room deposit is missing or not numeric. The legacy value is left untouched for owner review.',
      });
    }
  }

  for (const collection of ['reservations', 'payments', 'maintenance']) {
    for (const doc of dataset.docs[collection] || []) {
      if (hasErrorForPath(issues, doc.path)) continue;
      const changes = planRecord(collection, doc, dataset);
      if (Object.keys(changes).length > 0) {
        updates[collection].push({
          path: doc.path,
          id: doc.id,
          fields: Object.keys(changes).sort(),
          updates: changes,
        });
      }
    }
  }

  const knownOwners = new Set(ownerIds);
  for (const house of dataset.docs.boardingHouses || []) {
    if (!knownOwners.has(house.id)) {
      issues.push({
        severity: 'info',
        code: 'boarding_house_without_rooms',
        collection: 'boardingHouses',
        path: house.path,
        message:
          'Boarding house document has no rooms with a matching ownerId. It is left untouched.',
      });
    }
  }

  const ownerUsers = (dataset.docs.users || []).filter(
    (user) => asString(user.data.role) === 'owner',
  );
  for (const user of ownerUsers) {
    if (!knownOwners.has(user.id)) {
      issues.push({
        severity: 'info',
        code: 'owner_without_rooms',
        collection: 'users',
        path: user.path,
        message:
          'Owner account has no rooms. No boarding house document is created by this migration.',
      });
    }
  }

  const payments = dataset.docs.payments || [];
  const dataQuality = {
    payments: payments.length,
    paymentsMissingMethod: payments.filter(
      (doc) => !asString(doc.data.method),
    ).length,
    paymentsMissingType: payments.filter(
      (doc) => !hasField(doc.data, 'paymentType'),
    ).length,
    paymentsWithInvalidMonth: payments.filter(
      (doc) => !PAYMENT_MONTH_PATTERN.test(asString(doc.data.month)),
    ).length,
    verifiedPaymentsWithIncompleteVerification: payments.filter(
      (doc) =>
        asString(doc.data.status) === 'verified' &&
        (!hasField(doc.data, 'verifiedAt') ||
          !asString(doc.data.verifiedBy)),
    ).length,
    roomsWithTenantButNoUser: rooms.filter(
      (room) =>
        asString(room.data.tenantId) &&
        !dataset.usersById.has(asString(room.data.tenantId)),
    ).length,
  };

  const totals = {
    docsToUpdate: Object.values(updates).reduce(
      (sum, list) => sum + list.length,
      0,
    ),
    fieldsToAdd: Object.values(updates).reduce(
      (sum, list) =>
        sum + list.reduce((fieldSum, item) => fieldSum + item.fields.length, 0),
      0,
    ),
    housesToCreate: ownerPlans.filter((owner) => owner.action === 'create')
      .length,
    housesExisting: ownerPlans.filter((owner) => owner.action === 'exists')
      .length,
    errors: issues.filter((issue) => issue.severity === 'error').length,
    warnings: issues.filter((issue) => issue.severity === 'warning').length,
    info: issues.filter((issue) => issue.severity === 'info').length,
  };

  return {
    projectId: dataset.docs.projectId || null,
    ownerIds,
    ownerPlans,
    updates,
    issues,
    dataQuality,
    totals,
    paymentMonthlyRateTotal: round2(
      rooms
        .filter((room) => asString(room.data.status) === 'occupied')
        .reduce((sum, room) => sum + asNumber(room.data.monthlyRate), 0),
    ),
  };
}

function depositIsConfident(house) {
  return house.deposit.confident;
}

function hasErrorForPath(issues, documentPath) {
  return issues.some(
    (issue) => issue.severity === 'error' && issue.path === documentPath,
  );
}

function materialize(value) {
  if (value === SERVER_TIMESTAMP) return FieldValue.serverTimestamp();
  if (
    value instanceof Timestamp ||
    value instanceof GeoPoint ||
    value instanceof DocumentReference ||
    Buffer.isBuffer(value) ||
    value instanceof Uint8Array
  ) {
    return value;
  }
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

export async function applyPlan(db, plan, { allowPartial = false } = {}) {
  const errorPaths = new Set(
    plan.issues
      .filter((issue) => issue.severity === 'error')
      .map((issue) => issue.path),
  );

  const operations = [];

  for (const house of plan.ownerPlans) {
    if (house.action !== 'create') continue;
    if (!allowPartial && errorPaths.has(house.path)) continue;
    operations.push({
      type: 'create',
      path: house.path,
      data: materialize(house.data),
      label: 'boardingHouses',
    });
  }

  for (const collection of [
    'rooms',
    'reservations',
    'payments',
    'maintenance',
  ]) {
    for (const item of plan.updates[collection]) {
      if (!allowPartial && errorPaths.has(item.path)) continue;
      operations.push({
        type: 'update',
        path: item.path,
        data: materialize(item.updates),
        label: collection,
      });
    }
  }

  const result = {
    attempted: operations.length,
    written: 0,
    failed: [],
  };

  const chunkSize = 400;
  for (let start = 0; start < operations.length; start += chunkSize) {
    const chunk = operations.slice(start, start + chunkSize);
    const batch = db.batch();
    for (const operation of chunk) {
      const reference = db.doc(operation.path);
      if (operation.type === 'create') {
        batch.create(reference, operation.data);
      } else {
        batch.update(reference, operation.data);
      }
    }

    try {
      await batch.commit();
      result.written += chunk.length;
    } catch {
      // Retry one document at a time so one bad record cannot block a batch.
      for (const operation of chunk) {
        try {
          const reference = db.doc(operation.path);
          if (operation.type === 'create') {
            await reference.create(operation.data);
          } else {
            await reference.update(operation.data);
          }
          result.written += 1;
        } catch (error) {
          result.failed.push({
            path: operation.path,
            collection: operation.label,
            message: error instanceof Error ? error.message : String(error),
          });
        }
      }
    }
  }

  return result;
}

function check(name, ok, before, after) {
  return { name, ok, before, after };
}

export function verifyMetrics(before, after) {
  const checks = [];

  checks.push(
    check('document counts', same(before.counts, after.counts), before.counts, after.counts),
  );
  checks.push(
    check(
      'document id digests',
      same(before.idDigests, after.idDigests),
      before.idDigests,
      after.idDigests,
    ),
  );
  checks.push(
    check(
      'payment total',
      same(before.paymentTotal, after.paymentTotal),
      before.paymentTotal,
      after.paymentTotal,
    ),
  );
  checks.push(
    check(
      'payment totals by status',
      same(before.paymentStatusTotals, after.paymentStatusTotals),
      before.paymentStatusTotals,
      after.paymentStatusTotals,
    ),
  );
  checks.push(
    check(
      'payment preservation fields',
      same(
        before.paymentPreservationDigest,
        after.paymentPreservationDigest,
      ),
      before.paymentPreservationDigest,
      after.paymentPreservationDigest,
    ),
  );
  checks.push(
    check(
      'payment statuses',
      same(before.paymentStatusDigest, after.paymentStatusDigest),
      before.paymentStatusDigest,
      after.paymentStatusDigest,
    ),
  );
  checks.push(
    check(
      'payments by month',
      same(before.paymentsByMonth, after.paymentsByMonth),
      before.paymentsByMonth,
      after.paymentsByMonth,
    ),
  );
  checks.push(
    check(
      'reservation preservation fields',
      same(
        before.reservationPreservationDigest,
        after.reservationPreservationDigest,
      ),
      before.reservationPreservationDigest,
      after.reservationPreservationDigest,
    ),
  );
  checks.push(
    check(
      'room preservation fields',
      same(before.roomPreservationDigest, after.roomPreservationDigest),
      before.roomPreservationDigest,
      after.roomPreservationDigest,
    ),
  );
  checks.push(
    check(
      'maintenance preservation fields',
      same(
        before.maintenancePreservationDigest,
        after.maintenancePreservationDigest,
      ),
      before.maintenancePreservationDigest,
      after.maintenancePreservationDigest,
    ),
  );
  checks.push(
    check(
      'room statuses and tenant assignments',
      same(
        before.roomStatusAndTenantDigest,
        after.roomStatusAndTenantDigest,
      ),
      before.roomStatusAndTenantDigest,
      after.roomStatusAndTenantDigest,
    ),
  );
  checks.push(
    check(
      'reservation statuses',
      same(
        before.reservationStatusDigest,
        after.reservationStatusDigest,
      ),
      before.reservationStatusDigest,
      after.reservationStatusDigest,
    ),
  );
  checks.push(
    check(
      'maintenance statuses',
      same(
        before.maintenanceStatusDigest,
        after.maintenanceStatusDigest,
      ),
      before.maintenanceStatusDigest,
      after.maintenanceStatusDigest,
    ),
  );
  checks.push(
    check(
      'room deposit total',
      same(before.depositTotal, after.depositTotal),
      before.depositTotal,
      after.depositTotal,
    ),
  );

  return {
    ok: checks.every((item) => item.ok),
    checks,
  };
}

export function verifyCoverage(plan, datasetAfter) {
  const checks = [];
  const errorPaths = new Set(
    plan.issues
      .filter((issue) => issue.severity === 'error')
      .map((issue) => issue.path),
  );

  for (const room of datasetAfter.docs.rooms || []) {
    if (errorPaths.has(room.path)) continue;
    const ownerId = asString(room.data.ownerId);
    if (!ownerId) continue;
    checks.push(
      check(
        'room houseId',
        asString(room.data.houseId) === ownerId,
        ownerId,
        asString(room.data.houseId) || '(missing)',
      ),
    );
  }

  for (const collection of ['reservations', 'payments', 'maintenance']) {
    for (const doc of datasetAfter.docs[collection] || []) {
      if (errorPaths.has(doc.path)) continue;
      const room = datasetAfter.roomsById.get(asString(doc.data.roomId));
      if (!room) continue;
      const ownerId = asString(room.data.ownerId);
      if (!ownerId) continue;
      checks.push(
        check(
          `${collection} houseId`,
          asString(doc.data.houseId) === ownerId,
          ownerId,
          asString(doc.data.houseId) || '(missing)',
        ),
      );
    }
  }

  const housesById = new Map(
    (datasetAfter.docs.boardingHouses || []).map((house) => [house.id, house]),
  );
  for (const owner of plan.ownerPlans) {
    const house = housesById.get(owner.ownerId);
    checks.push(
      check(
        'boarding house exists',
        Boolean(house),
        owner.path,
        house ? house.path : '(missing)',
      ),
    );
    if (house) {
      checks.push(
        check(
          'boarding house ownerId',
          asString(house.data.ownerId) === owner.ownerId,
          owner.ownerId,
          asString(house.data.ownerId) || '(missing)',
        ),
      );
    }
  }

  return {
    ok: checks.every((item) => item.ok),
    checks,
  };
}

function same(left, right) {
  return JSON.stringify(left) === JSON.stringify(right);
}
