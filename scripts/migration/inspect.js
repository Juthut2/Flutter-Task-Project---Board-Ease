import {
  DocumentReference,
  GeoPoint,
  Timestamp,
} from 'firebase-admin/firestore';

import {
  ROOT_COLLECTIONS,
  computeMetrics,
  findReferenceIssues,
  formatMoney,
  listRootCollections,
  maskId,
  readDataset,
  readTree,
  summarizeIssues,
} from './lib/data.js';
import { initAdmin } from './lib/credentials.js';
import { buildPlan } from './lib/plan.js';
import { writeReport } from './lib/paths.js';

function typeName(value) {
  if (value === null) return 'null';
  if (value instanceof Timestamp) return 'timestamp';
  if (value instanceof GeoPoint) return 'geopoint';
  if (value instanceof DocumentReference) return 'reference';
  if (Array.isArray(value)) return 'array';
  if (typeof value === 'object') return 'map';
  return typeof value;
}

function describeSchema(documents) {
  const fields = {};
  for (const document of documents) {
    for (const [field, value] of Object.entries(document.data)) {
      const types = fields[field] || new Set();
      types.add(typeName(value));
      fields[field] = types;
    }
  }

  return Object.fromEntries(
    Object.entries(fields)
      .sort(([left], [right]) => left.localeCompare(right))
      .map(([field, types]) => [field, [...types].sort()]),
  );
}

async function findSubcollections(db, rootCollections) {
  const found = [];
  for (const root of rootCollections) {
    const snapshot = await db.collection(root).get();
    for (const document of snapshot.docs) {
      const children = await document.ref.listCollections();
      for (const child of children) {
        found.push(`${document.ref.path}/${child.id}`);
      }
    }
  }
  return found;
}

function maskedPath(value) {
  const parts = String(value).split('/');
  if (parts.length > 1) parts[parts.length - 1] = maskId(parts.at(-1));
  return parts.join('/');
}

function serializablePlan(plan) {
  return {
    ownerIds: plan.ownerIds,
    owners: plan.ownerPlans.map((owner) => ({
      ownerId: owner.ownerId,
      path: owner.path,
      roomCount: owner.roomCount,
      action: owner.action,
      existingOwnerId: owner.existingOwnerId,
      address: owner.address,
      reviewReasons: owner.reviewReasons,
      deposit: owner.deposit,
    })),
    updates: Object.fromEntries(
      Object.entries(plan.updates).map(([collection, items]) => [
        collection,
        items.map((item) => ({
          path: item.path,
          fields: item.fields,
        })),
      ]),
    ),
    issues: plan.issues,
    dataQuality: plan.dataQuality,
    totals: plan.totals,
    paymentMonthlyRateTotal: plan.paymentMonthlyRateTotal,
  };
}

async function main() {
  const { db, projectId, credentialSource } = initAdmin();
  const roots = await listRootCollections(db);
  const dataset = await readDataset(db);
  const metrics = computeMetrics(dataset);
  const issues = findReferenceIssues(dataset);
  const plan = buildPlan(dataset);

  const unknownCollections = roots.filter(
    (name) => !ROOT_COLLECTIONS.includes(name),
  );
  const unknownCounts = {};
  for (const name of unknownCollections) {
    unknownCounts[name] = (await readTree(db, name)).length;
  }
  const subcollections = await findSubcollections(db, roots);

  const schema = {};
  for (const name of ROOT_COLLECTIONS) {
    schema[name] = describeSchema(dataset.docs[name] || []);
  }

  const report = {
    formatVersion: 1,
    kind: 'inventory',
    createdAt: new Date().toISOString(),
    projectId,
    credentialSource,
    rootCollections: roots,
    unknownCollections: unknownCounts,
    subcollections,
    counts: metrics.counts,
    metrics,
    schema,
    issues: {
      summary: summarizeIssues(issues),
      items: issues,
    },
    plan: serializablePlan(plan),
  };

  const reportFile = writeReport('inventory', report);

  console.log('BoardEase Firestore inventory (read-only)');
  console.log(`Project: ${projectId}`);
  console.log(`Credential: ${credentialSource}`);
  console.log('');
  console.log('Root collections:');
  for (const name of roots) {
    const count = ROOT_COLLECTIONS.includes(name)
      ? metrics.counts[name]
      : unknownCounts[name];
    console.log(`  ${name}: ${count}`);
  }
  if (unknownCollections.length > 0) {
    console.log(
      `  WARNING unknown collections (left untouched): ${unknownCollections.join(', ')}`,
    );
  }
  if (subcollections.length > 0) {
    console.log(
      `  WARNING subcollections found: ${subcollections.join(', ')}`,
    );
  }

  console.log('');
  console.log('Fields by collection:');
  for (const name of ROOT_COLLECTIONS) {
    const fields = schema[name];
    console.log(
      `  ${name}: ${
        Object.keys(fields).length === 0
          ? '(empty)'
          : Object.entries(fields)
              .map(([field, types]) => `${field}<${types.join('|')}>`)
              .join(', ')
      }`,
    );
  }

  console.log('');
  console.log('Users by role:', JSON.stringify(metrics.usersByRole));
  console.log('Rooms by status:', JSON.stringify(metrics.roomsByStatus));
  console.log(
    'Reservations by status:',
    JSON.stringify(metrics.reservationsByStatus),
  );
  console.log(
    'Maintenance by status:',
    JSON.stringify(metrics.maintenanceByStatus),
  );
  console.log('Payments by status:', JSON.stringify(metrics.paymentsByStatus));
  console.log(
    `Payment total (all statuses): ${formatMoney(metrics.paymentTotal)}`,
  );
  console.log(
    `Payment totals by status: ${Object.entries(metrics.paymentStatusTotals)
      .map(([status, total]) => `${status}=${formatMoney(total)}`)
      .join(', ')}`,
  );
  console.log(`Room deposit total (legacy): ${formatMoney(metrics.depositTotal)}`);

  console.log('');
  console.log('Owners and houses:');
  if (plan.ownerPlans.length === 0) {
    console.log('  No rooms with ownerId were found.');
  }
  for (const owner of plan.ownerPlans) {
    console.log(
      `  ${maskId(owner.ownerId)} — ${owner.roomCount} rooms — house ${owner.action}`,
    );
    console.log(
      `    deposit: ${owner.deposit.months} month(s), confident=${owner.deposit.confident}, reason=${owner.deposit.reason}`,
    );
    if (owner.reviewReasons.length > 0) {
      console.log(`    review: ${owner.reviewReasons.join(', ')}`);
    }
  }

  console.log('');
  console.log(
    `Migration plan: ${plan.totals.docsToUpdate} document updates, ` +
      `${plan.totals.fieldsToAdd} fields, ${plan.totals.housesToCreate} house creates`,
  );
  console.log(
    `Issues: ${plan.totals.errors} errors, ${plan.totals.warnings} warnings, ${plan.totals.info} info`,
  );
  const notable = issues.filter((issue) => issue.severity !== 'info');
  for (const issue of notable.slice(0, 15)) {
    console.log(
      `  ${issue.severity.toUpperCase()} ${issue.code} at ${maskedPath(issue.path)}: ${issue.message}`,
    );
  }
  if (notable.length > 15) {
    console.log(`  ... ${notable.length - 15} more in the report`);
  }

  console.log('');
  console.log(`Report: ${reportFile}`);
  console.log('No writes were performed.');
}

main().catch((error) => {
  console.error(`Inspection failed: ${error.message}`);
  process.exitCode = 1;
});
