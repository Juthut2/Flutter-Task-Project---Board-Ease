import fs from 'node:fs';
import path from 'node:path';

import {
  computeMetrics,
  formatMoney,
  maskId,
  readDataset,
  readJson,
  ROOT_COLLECTIONS,
} from './lib/data.js';
import { initAdmin } from './lib/credentials.js';
import {
  applyMultiHousePlan,
  buildMultiHousePlan,
  serializableMultiHousePlan,
} from './lib/multi-house.js';
import { BACKUPS_DIR, writeReport } from './lib/paths.js';

function parseArgs(argv) {
  const options = { apply: false, backup: null };
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--apply') options.apply = true;
    else if (arg === '--backup') {
      options.backup = argv[index + 1];
      index += 1;
    } else if (arg === '--help' || arg === '-h') {
      console.log(
        'Usage: node migrate-multi-house.js [--apply] [--backup <directory>]',
      );
      console.log('');
      console.log('  (no flags)       dry run: plan and report only');
      console.log(
        '  --apply          write the plan (requires a verified backup)',
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }
  return options;
}

function backupCandidates(explicit) {
  if (explicit) {
    return [path.resolve(explicit), path.join(BACKUPS_DIR, explicit)];
  }
  if (!fs.existsSync(BACKUPS_DIR)) return [];
  return fs
    .readdirSync(BACKUPS_DIR, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => path.join(BACKUPS_DIR, entry.name))
    .sort()
    .reverse();
}

function validateBackup(directory, projectId, dataset) {
  const manifestFile = path.join(directory, 'manifest.json');
  if (!fs.existsSync(manifestFile)) return null;
  let manifest;
  try {
    manifest = readJson(manifestFile);
  } catch {
    return null;
  }
  if (manifest.formatVersion !== 1 || manifest.projectId !== projectId) {
    return null;
  }
  if (!Array.isArray(manifest.collections)) return null;
  const byName = new Map(
    manifest.collections.map((collection) => [collection.name, collection]),
  );
  let totalDocuments = 0;
  for (const collection of manifest.collections) {
    const file = path.join(directory, collection.file);
    if (!fs.existsSync(file)) return null;
    const parsed = readJson(file);
    if (
      !Array.isArray(parsed.documents) ||
      parsed.documents.length !== collection.documents
    ) {
      return null;
    }
    totalDocuments += parsed.documents.length;
  }
  if (totalDocuments !== manifest.totalDocuments) return null;

  // A backup is only safe if it covers every collection the migration can
  // touch and still matches the live document counts. This rejects the older
  // Phase 0 backup, which predates boardingHouses and used a different shape.
  for (const name of ROOT_COLLECTIONS) {
    const collection = byName.get(name);
    const liveCount = (dataset.docs[name] || []).length;
    if (liveCount === 0) {
      if (collection && collection.documents !== 0) return null;
      continue;
    }
    if (!collection || collection.documents !== liveCount) return null;
  }
  return { directory, manifest, totalDocuments };
}

function resolveBackup(projectId, explicit, dataset) {
  for (const directory of backupCandidates(explicit)) {
    const backup = validateBackup(directory, projectId, dataset);
    if (backup) return backup;
  }
  throw new Error(
    'No verified backup matches the current data. Run ' +
      '"npm run backup -- --with-auth-export" immediately before applying, ' +
      'then pass its directory with --backup.',
  );
}

function printSummary(plan) {
  console.log('');
  console.log(`Owners with rooms: ${plan.ownerPlans.length}`);
  for (const owner of plan.ownerPlans) {
    console.log(
      `  ${maskId(owner.ownerId)} — ${owner.roomCount} rooms → house ` +
        `${maskId(owner.targetId)} (${owner.targetSource})`,
    );
  }
  console.log('');
  console.log(
    `Plan: ${plan.totals.housesToCreate} house creates, ` +
      `${plan.totals.housesToArchive} legacy archives, ` +
      `${plan.totals.roomsToUpdate} room updates, ` +
      `${plan.totals.reservationsToUpdate} reservation updates, ` +
      `${plan.totals.paymentsToUpdate} payment updates, ` +
      `${plan.totals.maintenanceToUpdate} maintenance updates`,
  );
  console.log(`Payments preserved (all statuses): ${formatMoney(plan.paymentTotal)}`);
  console.log('');
  console.log(
    `Issues: ${plan.totals.errors} errors, ${plan.totals.warnings} warnings`,
  );
  for (const issue of plan.issues.slice(0, 20)) {
    console.log(
      `  ${issue.severity.toUpperCase()} ${issue.code}: ${issue.message}`,
    );
  }
  if (plan.issues.length > 20) {
    console.log(`  ... ${plan.issues.length - 20} more in the report`);
  }
}

function preservationChecks(before, after) {
  const checks = [
    ['payment total', before.paymentTotal, after.paymentTotal],
    [
      'payment totals by status',
      before.paymentStatusTotals,
      after.paymentStatusTotals,
    ],
    ['payment statuses', before.paymentsByStatus, after.paymentsByStatus],
    ['room statuses', before.roomsByStatus, after.roomsByStatus],
    [
      'room status and tenant digest',
      before.roomStatusAndTenantDigest,
      after.roomStatusAndTenantDigest,
    ],
    [
      'reservation statuses',
      before.reservationStatusDigest,
      after.reservationStatusDigest,
    ],
    [
      'maintenance statuses',
      before.maintenanceStatusDigest,
      after.maintenanceStatusDigest,
    ],
    ['deposit total', before.depositTotal, after.depositTotal],
  ];
  return checks.map(([name, left, right]) => ({
    name,
    ok: JSON.stringify(left) === JSON.stringify(right),
    before: left,
    after: right,
  }));
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const startedAt = new Date().toISOString();
  const { db, projectId, credentialSource } = initAdmin();
  const dataset = await readDataset(db);
  const plan = buildMultiHousePlan(db, dataset);
  const mode = options.apply ? 'APPLY' : 'DRY RUN';

  console.log(`BoardEase Phase F.5 multi-house migration — ${mode}`);
  console.log(`Project: ${projectId}`);
  console.log(`Credential: ${credentialSource}`);
  printSummary(plan);

  if (!options.apply) {
    const reportFile = writeReport('multi-house-dry-run', {
      formatVersion: 1,
      kind: 'multi-house-dry-run',
      projectId,
      credentialSource,
      startedAt,
      finishedAt: new Date().toISOString(),
      plan: serializableMultiHousePlan(plan),
    });
    console.log('');
    console.log(`Report: ${reportFile}`);
    console.log('DRY RUN: no writes performed.');
    return;
  }

  if (plan.totals.errors > 0) {
    throw new Error(
      `Migration has ${plan.totals.errors} error(s). Resolve them before applying.`,
    );
  }
  const backup = resolveBackup(projectId, options.backup, dataset);
  console.log('');
  console.log(
    `Backup verified: ${backup.directory} (${backup.totalDocuments} documents)`,
  );

  const beforeMetrics = computeMetrics(dataset);
  const apply = await applyMultiHousePlan(db, plan);
  const afterDataset = await readDataset(db);
  const afterMetrics = computeMetrics(afterDataset);
  const preservation = preservationChecks(beforeMetrics, afterMetrics);
  const replan = buildMultiHousePlan(db, afterDataset);
  const idempotent =
    replan.totals.housesToCreate === 0 &&
    replan.updates.length === 0 &&
    replan.totals.errors === 0;
  const ok =
    apply.failed.length === 0 &&
    preservation.every((check) => check.ok) &&
    idempotent;

  console.log('');
  console.log(
    `Writes: ${apply.written}/${apply.attempted} succeeded, ` +
      `${apply.failed.length} failed`,
  );
  for (const failure of apply.failed.slice(0, 20)) {
    console.log(`  FAILED ${failure.path}: ${failure.message}`);
  }
  for (const check of preservation.filter((item) => !item.ok)) {
    console.log(
      `  FAILED ${check.name}: before=${JSON.stringify(check.before)} ` +
        `after=${JSON.stringify(check.after)}`,
    );
  }
  console.log(
    `Idempotency re-plan: ${idempotent ? 'PASS' : 'FAIL'} ` +
      `(${replan.totals.housesToCreate} creates, ` +
      `${replan.updates.length} updates remain)`,
  );

  const reportFile = writeReport('multi-house-apply', {
    formatVersion: 1,
    kind: 'multi-house-apply',
    projectId,
    credentialSource,
    startedAt,
    finishedAt: new Date().toISOString(),
    backup: {
      directory: backup.directory,
      createdAt: backup.manifest.createdAt,
      totalDocuments: backup.totalDocuments,
    },
    plan: serializableMultiHousePlan(plan),
    apply,
    preservation,
    idempotency: {
      ok: idempotent,
      totals: replan.totals,
      remainingUpdates: replan.updates,
    },
    ok,
  });
  console.log('');
  console.log(`Report: ${reportFile}`);
  console.log(
    ok
      ? 'Multi-house migration PASSED. Review the report before publishing rules.'
      : 'Multi-house migration FAILED. Inspect the report and do not publish.',
  );
  if (!ok) process.exitCode = 1;
}

main().catch((error) => {
  console.error(`Multi-house migration failed: ${error.message}`);
  process.exitCode = 1;
});
