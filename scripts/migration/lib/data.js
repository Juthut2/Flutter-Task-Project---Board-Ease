import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

import { Timestamp } from 'firebase-admin/firestore';

export const ROOT_COLLECTIONS = [
  'users',
  'rooms',
  'reservations',
  'payments',
  'maintenance',
  'boardingHouses',
];

export const LEGACY_COLLECTIONS = [
  'users',
  'rooms',
  'reservations',
  'payments',
  'maintenance',
];

export function asString(value) {
  return typeof value === 'string' ? value.trim() : '';
}

export function asNumber(value) {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

export function isTimestamp(value) {
  return value instanceof Timestamp;
}

export function timestampMillis(value) {
  return value instanceof Timestamp ? value.toMillis() : null;
}

export function round2(value) {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

export function expectTimestamp(value) {
  if (value instanceof Timestamp) return value.toDate().toISOString();
  return null;
}

export function maskId(value) {
  const id = asString(value);
  if (!id) return '(empty)';
  if (id.length <= 10) return `${id.slice(0, 3)}…`;
  return `${id.slice(0, 6)}…${id.slice(-4)}`;
}

export function timestampSlug(date = new Date()) {
  return date.toISOString().replace(/[:.]/g, '-');
}

export function formatMoney(value) {
  return new Intl.NumberFormat('en-PH', {
    style: 'currency',
    currency: 'PHP',
    maximumFractionDigits: 2,
  }).format(round2(asNumber(value)));
}

export function ensureDirectory(directory) {
  fs.mkdirSync(directory, { recursive: true });
}

export function writeJson(file, value) {
  ensureDirectory(path.dirname(file));
  fs.writeFileSync(file, `${JSON.stringify(value, null, 2)}\n`, 'utf8');
}

export function readJson(file) {
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

export async function listRootCollections(db) {
  const collections = await db.listCollections();
  return collections.map((collection) => collection.id).sort();
}

export async function readRootCollection(db, name) {
  const snapshot = await db.collection(name).get();
  return snapshot.docs.map((doc) => ({
    id: doc.id,
    path: doc.ref.path,
    data: doc.data(),
  }));
}

export async function readDataset(db, collections = ROOT_COLLECTIONS) {
  const docs = {};
  for (const name of collections) {
    docs[name] = await readRootCollection(db, name);
  }

  return {
    docs,
    usersById: new Map((docs.users || []).map((doc) => [doc.id, doc])),
    roomsById: new Map((docs.rooms || []).map((doc) => [doc.id, doc])),
  };
}

/**
 * Read a collection and every nested subcollection. The current BoardEase
 * schema has no subcollections, but the backup should not silently skip them.
 */
export async function readTree(db, collectionPath) {
  const snapshot = await db.collection(collectionPath).get();
  const documents = snapshot.docs.map((doc) => ({
    id: doc.id,
    path: doc.ref.path,
    data: doc.data(),
  }));

  for (const doc of snapshot.docs) {
    const children = await doc.ref.listCollections();
    for (const child of children) {
      const nested = await readTree(db, `${doc.ref.path}/${child.id}`);
      documents.push(...nested);
    }
  }

  return documents;
}

function countBy(values) {
  const counts = {};
  for (const value of values) {
    const key = value || '(missing)';
    counts[key] = (counts[key] || 0) + 1;
  }
  return sortObject(counts);
}

function sortObject(value) {
  return Object.fromEntries(
    Object.entries(value).sort(([left], [right]) => left.localeCompare(right)),
  );
}

function statusKey(value) {
  const text = asString(value);
  return text || '(missing)';
}

function digestLines(lines) {
  return crypto
    .createHash('sha256')
    .update(lines.slice().sort().join('\n'))
    .digest('hex');
}

function idDigest(documents) {
  return digestLines(documents.map((doc) => doc.id));
}

export function computeMetrics(dataset, collections = ROOT_COLLECTIONS) {
  const docs = dataset.docs;
  const users = docs.users || [];
  const rooms = docs.rooms || [];
  const reservations = docs.reservations || [];
  const payments = docs.payments || [];
  const maintenance = docs.maintenance || [];

  const paymentStatusTotals = {};
  const paymentsByMonth = {};
  let paymentTotal = 0;

  for (const doc of payments) {
    const amount = asNumber(doc.data.amount);
    const status = statusKey(doc.data.status);
    const month = asString(doc.data.month) || '(missing)';

    paymentTotal += amount;
    paymentStatusTotals[status] = round2(
      (paymentStatusTotals[status] || 0) + amount,
    );

    const bucket = paymentsByMonth[month] || {
      count: 0,
      total: 0,
      verifiedTotal: 0,
    };
    bucket.count += 1;
    bucket.total = round2(bucket.total + amount);
    if (status === 'verified') {
      bucket.verifiedTotal = round2(bucket.verifiedTotal + amount);
    }
    paymentsByMonth[month] = bucket;
  }

  const ownerRoomCounts = {};
  for (const room of rooms) {
    const ownerId = asString(room.data.ownerId) || '(missing)';
    ownerRoomCounts[ownerId] = (ownerRoomCounts[ownerId] || 0) + 1;
  }

  return {
    counts: Object.fromEntries(
      collections.map((name) => [name, (docs[name] || []).length]),
    ),
    idDigests: Object.fromEntries(
      collections.map((name) => [name, idDigest(docs[name] || [])]),
    ),
    usersByRole: countBy(users.map((doc) => statusKey(doc.data.role))),
    ownerRoomCounts: sortObject(ownerRoomCounts),
    roomsByStatus: countBy(rooms.map((doc) => statusKey(doc.data.status))),
    reservationsByStatus: countBy(
      reservations.map((doc) => statusKey(doc.data.status)),
    ),
    maintenanceByStatus: countBy(
      maintenance.map((doc) => statusKey(doc.data.status)),
    ),
    paymentsByStatus: countBy(payments.map((doc) => statusKey(doc.data.status))),
    paymentsByMonth: sortObject(paymentsByMonth),
    paymentTotal: round2(paymentTotal),
    paymentStatusTotals: sortObject(paymentStatusTotals),
    paymentStatusDigest: digestLines(
      payments.map((doc) => `${doc.id}:${statusKey(doc.data.status)}`),
    ),
    paymentPreservationDigest: digestLines(
      payments.map((doc) =>
        JSON.stringify([
          doc.id,
          asString(doc.data.roomId),
          asString(doc.data.tenantId),
          asNumber(doc.data.amount),
          asString(doc.data.month),
          asString(doc.data.method) || null,
          asString(doc.data.proofUrl) || null,
          statusKey(doc.data.status),
          timestampMillis(doc.data.createdAt),
          timestampMillis(doc.data.verifiedAt),
          asString(doc.data.verifiedBy) || null,
        ]),
      ),
    ),
    reservationStatusDigest: digestLines(
      reservations.map((doc) => `${doc.id}:${statusKey(doc.data.status)}`),
    ),
    reservationPreservationDigest: digestLines(
      reservations.map((doc) =>
        JSON.stringify([
          doc.id,
          asString(doc.data.roomId),
          asString(doc.data.tenantId),
          statusKey(doc.data.status),
          timestampMillis(doc.data.moveInDate),
          timestampMillis(doc.data.createdAt),
        ]),
      ),
    ),
    maintenanceStatusDigest: digestLines(
      maintenance.map((doc) => `${doc.id}:${statusKey(doc.data.status)}`),
    ),
    maintenancePreservationDigest: digestLines(
      maintenance.map((doc) =>
        JSON.stringify([
          doc.id,
          asString(doc.data.roomId),
          asString(doc.data.tenantId),
          asString(doc.data.title),
          asString(doc.data.description),
          asString(doc.data.photoUrl) || null,
          statusKey(doc.data.status),
          timestampMillis(doc.data.createdAt),
        ]),
      ),
    ),
    roomStatusAndTenantDigest: digestLines(
      rooms.map(
        (doc) =>
          `${doc.id}:${statusKey(doc.data.status)}:${asString(doc.data.tenantId)}`,
      ),
    ),
    roomPreservationDigest: digestLines(
      rooms.map((doc) =>
        JSON.stringify([
          doc.id,
          asString(doc.data.ownerId),
          asString(doc.data.name),
          asNumber(doc.data.monthlyRate),
          asNumber(doc.data.deposit),
          asNumber(doc.data.capacity),
          statusKey(doc.data.status),
          asString(doc.data.tenantId) || null,
          timestampMillis(doc.data.createdAt),
        ]),
      ),
    ),
    depositTotal: round2(
      rooms.reduce((total, doc) => total + asNumber(doc.data.deposit), 0),
    ),
    occupiedRoomsWithoutTenant: rooms.filter(
      (doc) =>
        asString(doc.data.status) === 'occupied' &&
        !asString(doc.data.tenantId),
    ).length,
  };
}

export function findReferenceIssues(dataset) {
  const issues = [];
  const add = (severity, code, collection, documentPath, message, details) => {
    issues.push({
      severity,
      code,
      collection,
      path: documentPath,
      message,
      ...(details ? { details } : {}),
    });
  };

  const { usersById, roomsById } = dataset;

  for (const room of dataset.docs.rooms || []) {
    const ownerId = asString(room.data.ownerId);
    const tenantId = asString(room.data.tenantId);
    const status = asString(room.data.status);
    const existingHouseId = asString(room.data.houseId);

    if (!ownerId) {
      add(
        'error',
        'room_missing_owner',
        'rooms',
        room.path,
        'Room has no ownerId, so its houseId cannot be determined.',
      );
    } else {
      const owner = usersById.get(ownerId);
      if (!owner) {
        add(
          'warning',
          'room_owner_user_missing',
          'rooms',
          room.path,
          'Room owner has no users document. Ownership is still taken from room.ownerId.',
          { ownerId },
        );
      } else if (asString(owner.data.role) !== 'owner') {
        add(
          'warning',
          'room_owner_role_mismatch',
          'rooms',
          room.path,
          'Room ownerId belongs to a users document whose role is not owner.',
          { ownerId, role: asString(owner.data.role) || '(missing)' },
        );
      }

      if (existingHouseId && existingHouseId !== ownerId) {
        add(
          'error',
          'house_id_conflict',
          'rooms',
          room.path,
          'Room already has a houseId that differs from its ownerId; it will not be overwritten.',
          { existingHouseId, ownerId },
        );
      }
    }

    if (tenantId && !usersById.has(tenantId)) {
      add(
        'warning',
        'room_tenant_user_missing',
        'rooms',
        room.path,
        'Room tenantId has no users document, so tenant snapshots cannot be captured.',
        { tenantId },
      );
    }

    if (status === 'occupied' && !tenantId) {
      add(
        'warning',
        'occupied_room_without_tenant',
        'rooms',
        room.path,
        'Room is occupied but has no tenantId. The assignment is preserved as-is.',
      );
    }

    if (tenantId && status && status !== 'occupied') {
      add(
        'warning',
        'tenant_on_non_occupied_room',
        'rooms',
        room.path,
        'Room has a tenantId but is not marked occupied. The assignment is preserved as-is.',
        { status },
      );
    }
  }

  const recordCollections = ['reservations', 'payments', 'maintenance'];
  for (const name of recordCollections) {
    for (const doc of dataset.docs[name] || []) {
      const roomId = asString(doc.data.roomId);
      const tenantId = asString(doc.data.tenantId);
      const existingHouseId = asString(doc.data.houseId);

      if (!roomId) {
        add(
          'error',
          'record_missing_room',
          name,
          doc.path,
          'Record has no roomId, so its houseId cannot be determined.',
        );
      } else {
        const room = roomsById.get(roomId);
        if (!room) {
          add(
            'error',
            'record_room_not_found',
            name,
            doc.path,
            'Referenced room does not exist, so its houseId cannot be determined.',
            { roomId },
          );
        } else {
          const ownerId = asString(room.data.ownerId);
          if (!ownerId) {
            add(
              'error',
              'record_room_owner_missing',
              name,
              doc.path,
              'Referenced room has no ownerId, so houseId cannot be determined.',
              { roomId },
            );
          } else if (existingHouseId && existingHouseId !== ownerId) {
            add(
              'error',
              'house_id_conflict',
              name,
              doc.path,
              'Record already has a houseId that differs from the room ownerId; it will not be overwritten.',
              { existingHouseId, ownerId, roomId },
            );
          }
        }
      }

      if (!tenantId) {
        add(
          'warning',
          'record_missing_tenant',
          name,
          doc.path,
          'Record has no tenantId. It is preserved, but tenant snapshots cannot be captured.',
        );
      } else if (!usersById.has(tenantId)) {
        add(
          'warning',
          'tenant_snapshot_unavailable',
          name,
          doc.path,
          'Tenant has no users document, so tenant snapshots cannot be captured.',
          { tenantId },
        );
      }
    }
  }

  return issues;
}

export function summarizeIssues(issues) {
  const summary = { error: 0, warning: 0, info: 0 };
  for (const issue of issues) {
    summary[issue.severity] = (summary[issue.severity] || 0) + 1;
  }
  return summary;
}
