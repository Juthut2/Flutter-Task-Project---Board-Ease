import fs from 'node:fs';
import path from 'node:path';

import {
  LEGACY_COLLECTIONS,
  ROOT_COLLECTIONS,
  computeMetrics,
  formatMoney,
  maskId,
  readDataset,
  readJson,
} from './lib/data.js';
import { decodeValue, encodeValue } from './lib/codec.js';
import { initAdmin } from './lib/credentials.js';
import {
  applyPlan,
  buildPlan,
  verifyCoverage,
  verifyMetrics,
} from './lib/plan.js';
import { BACKUPS_DIR, writeReport } from './lib/paths.js';

function parseArgs(argv) {
  const options = {
    apply: false,
    verify: false,
    allowPartial: false,
    backup: null,
  };

  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--apply') {
      options.apply = true;
    } else if (arg === '--verify') {
      options.verify = true;
    } else if (arg === '--allow-partial') {
      options.allowPartial = true;
    } else if (arg === '--backup') {
      options.backup = argv[index + 1];
      index += 1;
    } else if (arg === '--help' || arg === '-h') {
      console.log(
        'Usage: node migrate.js [--apply] [--verify] [--allow-partial] [--backup <directory>]',
      );
      console.log('');
      console.log('  (no flags)       dry run: plan and report only');
      console.log('  --apply          write the plan (requires a verified backup)');
      console.log('  --verify         check that a completed migration is consistent');
      console.log(
        '  --allow-partial  apply safe records even when other records have errors',
      );
      console.log(
        '  --backup <dir>   use a specific backup instead of the latest one',
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }

  if (options.apply && options.verify) {
    throw new Error('Use either --apply or --verify, not both.');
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

function validateBackup(directory, projectId) {
  const manifestFile = path.join(directory, 'manifest.json');
  if (!fs.existsSync(manifestFile)) return null;

  let manifest;
  try {
    manifest = readJson(manifestFile);
  } catch {
    return null;
  }

  if (manifest.formatVersion !== 1) return null;
  if (manifest.projectId !== projectId) return null;
  if (!Array.isArray(manifest.collections)) return null;

  let totalDocuments = 0;
  for (const collection of manifest.collections) {
    const file = path.join(directory, collection.file);
    if (!fs.existsSync(file)) return null;
    let parsed;
    try {
      parsed = readJson(file);
    } catch {
      return null;
    }
    if (
      !Array.isArray(parsed.documents) ||
      parsed.documents.length !== collection.documents
    ) {
      return null;
    }
    totalDocuments += parsed.documents.length;
  }

  if (totalDocuments !== manifest.totalDocuments) return null;

  return { directory, manifest, totalDocuments };
}

function resolveBackup(projectId, explicit) {
  for (const directory of backupCandidates(explicit)) {
    const backup = validateBackup(directory, projectId);
    if (backup) return backup;
  }

  throw new Error(
    'No verified backup found. Run "npm run backup -- --with-auth-export" ' +
      'and review the result before applying the migration.',
  );
}

function loadBackupDataset(backup, db) {
  const docs = Object.fromEntries(
    ROOT_COLLECTIONS.map((name) => [name, []]),
  );

  for (const collection of backup.manifest.collections) {
    const parsed = readJson(path.join(backup.directory, collection.file));
    const documents = parsed.documents.map((document) => ({
      id: document.id,
      path: document.path,
      data: decodeValue(document.data, db),
    }));
    if (!docs[collection.name]) docs[collection.name] = [];
    docs[collection.name].push(...documents);
  }

  return {
    docs,
    usersById: new Map((docs.users || []).map((document) => [document.id, document])),
    roomsById: new Map((docs.rooms || []).map((document) => [document.id, document])),
  };
}

function serializablePlan(plan) {
  return {
    ownerIds: plan.ownerIds,
    owners: plan.ownerPlans.map((owner) => ({
      ...owner,
      data: owner.data ? encodeValue(owner.data) : null,
    })),
    updates: Object.fromEntries(
      Object.entries(plan.updates).map(([collection, items]) => [
        collection,
        items.map((item) => ({
          ...item,
          updates: encodeValue(item.updates),
        })),
      ]),
    ),
    issues: plan.issues,
    dataQuality: plan.dataQuality,
    totals: plan.totals,
    paymentMonthlyRateTotal: plan.paymentMonthlyRateTotal,
  };
}

function maskedPath(value) {
  const parts = String(value).split('/');
  if (parts.length > 1) parts[parts.length - 1] = maskId(parts.at(-1));
  return parts.join('/');
}

function printSummary(plan, metrics, mode) {
  console.log('');
  console.log(`Mode: ${mode}`);
  console.log(
    `Collections: ${Object.entries(metrics.counts)
      .map(([name, count]) => `${name}=${count}`)
      .join(', ')}`,
  );
  console.log(
    `Payment total (all statuses): ${formatMoney(metrics.paymentTotal)}`,
  );
  console.log(
    `Payment totals by status: ${Object.entries(metrics.paymentStatusTotals)
      .map(([status, total]) => `${status}=${formatMoney(total)}`)
      .join(', ') || '(none)'}`,
  );

  console.log('');
  console.log('Owners and houses:');
  if (plan.ownerPlans.length === 0) {
    console.log('  No rooms with ownerId were found; nothing to migrate.');
  }
  for (const owner of plan.ownerPlans) {
    console.log(
      `  ${maskId(owner.ownerId)} — ${owner.roomCount} rooms — house ${owner.action}`,
    );
    console.log(
      `    legacy deposit mapping: ${owner.deposit.months} month(s), ` +
        `confident=${owner.deposit.confident} (${owner.deposit.reason})`,
    );
    if (owner.reviewReasons.length > 0) {
      console.log(`    owner review: ${owner.reviewReasons.join(', ')}`);
    }
  }

  console.log('');
  console.log(
    `Plan: ${plan.totals.docsToUpdate} document updates, ` +
      `${plan.totals.fieldsToAdd} fields, ${plan.totals.housesToCreate} house creates, ` +
      `${plan.totals.housesExisting} houses existing`,
  );
  console.log(
    `Legacy data quality: ${plan.dataQuality.paymentsMissingMethod} payments without method, ` +
      `${plan.dataQuality.paymentsMissingType} without type, ` +
      `${plan.dataQuality.paymentsWithInvalidMonth} with invalid month, ` +
      `${plan.dataQuality.verifiedPaymentsWithIncompleteVerification} verified payments with incomplete verification fields`,
  );

  console.log('');
  console.log(
    `Issues: ${plan.totals.errors} errors, ${plan.totals.warnings} warnings, ${plan.totals.info} info`,
  );
  const notable = plan.issues.filter((issue) => issue.severity !== 'info');
  for (const issue of notable.slice(0, 20)) {
    console.log(
      `  ${issue.severity.toUpperCase()} ${issue.code} at ${maskedPath(issue.path)}: ${issue.message}`,
    );
  }
  if (notable.length > 20) {
    console.log(`  ... ${notable.length - 20} more in the report`);
  }
}

function printChecks(title, result) {
  console.log('');
  console.log(
    `${title}: ${result.ok ? 'PASS' : 'FAIL'}`,
  );
  for (const check of result.checks) {
    if (!check.ok) {
      console.log(
        `  FAIL ${check.name}: before=${JSON.stringify(check.before)} after=${JSON.stringify(check.after)}`,
      );
    }
  }
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const startedAt = new Date().toISOString();
  const { db, projectId, credentialSource } = initAdmin();

  const dataset = await readDataset(db);
  const metrics = computeMetrics(dataset);
  const plan = buildPlan(dataset);

  const mode = options.verify
    ? 'VERIFY'
    : options.apply
      ? 'APPLY'
      : 'DRY RUN';

  console.log(`BoardEase Phase 0 migration — ${mode}`);
  console.log(`Project: ${projectId}`);
  console.log(`Credential: ${credentialSource}`);
  printSummary(plan, metrics, mode);

  if (options.verify) {
    const coverage = verifyCoverage(plan, dataset);
    const backup = resolveBackup(projectId, options.backup);
    const backupDataset = loadBackupDataset(backup, db);
    const backupComparison = verifyMetrics(
      computeMetrics(backupDataset, LEGACY_COLLECTIONS),
      computeMetrics(dataset, LEGACY_COLLECTIONS),
    );
    const complete =
      plan.totals.docsToUpdate === 0 &&
      plan.totals.housesToCreate === 0 &&
      plan.totals.errors === 0;
    const result = {
      ok: coverage.ok && backupComparison.ok && complete,
      checks: [
        {
          name: 'plan has no pending writes',
          ok: complete,
          before: null,
          after: plan.totals,
        },
        ...backupComparison.checks,
        ...coverage.checks,
      ],
    };

    printChecks('Backup comparison', backupComparison);
    printChecks('Coverage verification', coverage);
    printChecks('Verification', { ok: result.ok, checks: [] });
    const reportFile = writeReport('migration-verify', {
      formatVersion: 1,
      kind: 'migration-verify',
      projectId,
      credentialSource,
      startedAt,
      finishedAt: new Date().toISOString(),
      backup: {
        directory: backup.directory,
        createdAt: backup.manifest.createdAt,
        totalDocuments: backup.totalDocuments,
      },
      metrics,
      plan: serializablePlan(plan),
      backupComparison,
      coverage,
      verification: result,
    });
    console.log('');
    console.log(`Report: ${reportFile}`);
    if (!result.ok) process.exitCode = 1;
    return;
  }

  if (!options.apply) {
    const reportFile = writeReport('migration-dry-run', {
      formatVersion: 1,
      kind: 'migration-dry-run',
      projectId,
      credentialSource,
      startedAt,
      finishedAt: new Date().toISOString(),
      metrics,
      plan: serializablePlan(plan),
    });
    console.log('');
    console.log(`Report: ${reportFile}`);
    console.log('DRY RUN: no writes performed.');
    if (plan.totals.errors > 0) {
      console.log(
        'Apply is blocked while errors remain unless each record is fixed or --allow-partial is used.',
      );
    }
    return;
  }

  if (plan.totals.errors > 0 && !options.allowPartial) {
    throw new Error(
      `Migration has ${plan.totals.errors} error(s). Resolve the affected ` +
        'records or re-run with --allow-partial to migrate only safely ' +
        'determined records.',
    );
  }

  const backup = resolveBackup(projectId, options.backup);
  console.log('');
  console.log(
    `Backup verified: ${backup.directory} (${backup.totalDocuments} documents)`,
  );

  const applyResult = await applyPlan(db, plan, {
    allowPartial: options.allowPartial,
  });
  const afterDataset = await readDataset(db);
  const afterMetrics = computeMetrics(afterDataset);
  const afterLegacyMetrics = computeMetrics(
    afterDataset,
    LEGACY_COLLECTIONS,
  );
  const beforeLegacyMetrics = computeMetrics(dataset, LEGACY_COLLECTIONS);
  const verification = verifyMetrics(
    beforeLegacyMetrics,
    afterLegacyMetrics,
  );
  const coverage = verifyCoverage(plan, afterDataset);

  const beforeHouseCount = (dataset.docs.boardingHouses || []).length;
  const expectedHouseCount = beforeHouseCount + plan.totals.housesToCreate;
  const actualHouseCount = (afterDataset.docs.boardingHouses || []).length;
  const houseCheck = {
    ok: actualHouseCount === expectedHouseCount,
    checks: [
      {
        name: 'boarding house count after apply',
        ok: actualHouseCount === expectedHouseCount,
        before: expectedHouseCount,
        after: actualHouseCount,
      },
    ],
  };

  const idempotencyPlan = buildPlan(afterDataset);
  const idempotency = {
    ok:
      idempotencyPlan.totals.docsToUpdate === 0 &&
      idempotencyPlan.totals.housesToCreate === 0,
    totals: idempotencyPlan.totals,
  };

  const backupDataset = loadBackupDataset(backup, db);
  const backupComparison = verifyMetrics(
    computeMetrics(backupDataset, LEGACY_COLLECTIONS),
    computeMetrics(afterDataset, LEGACY_COLLECTIONS),
  );

  const ok =
    applyResult.failed.length === 0 &&
    verification.ok &&
    coverage.ok &&
    houseCheck.ok &&
    idempotency.ok &&
    backupComparison.ok;

  printChecks('Before/after legacy-data verification', verification);
  printChecks('Coverage verification', coverage);
  printChecks('Boarding house verification', houseCheck);
  printChecks('Backup comparison', backupComparison);
  console.log(
    `Idempotency re-plan: ${idempotency.ok ? 'PASS' : 'FAIL'} ` +
      `(${idempotency.totals.docsToUpdate} updates, ${idempotency.totals.housesToCreate} creates remain)`,
  );
  console.log('');
  console.log(
    `Writes: ${applyResult.written}/${applyResult.attempted} succeeded, ${applyResult.failed.length} failed`,
  );
  for (const failure of applyResult.failed.slice(0, 20)) {
    console.log(
      `  FAILED ${maskedPath(failure.path)}: ${failure.message}`,
    );
  }

  const reportFile = writeReport('migration-apply', {
    formatVersion: 1,
    kind: 'migration-apply',
    projectId,
    credentialSource,
    startedAt,
    finishedAt: new Date().toISOString(),
    backup: {
      directory: backup.directory,
      createdAt: backup.manifest.createdAt,
      totalDocuments: backup.totalDocuments,
    },
    before: metrics,
    plan: serializablePlan(plan),
    apply: applyResult,
    after: afterMetrics,
    verification,
    coverage,
    houseCheck,
    backupComparison,
    idempotency,
    ok,
  });

  console.log('');
  console.log(`Report: ${reportFile}`);
  console.log(
    ok
      ? 'Migration verification PASSED. Review the report, then start Phase A only after owner confirmation.'
      : 'Migration verification FAILED. Do not proceed to Phase A; inspect the report.',
  );
  if (!ok) process.exitCode = 1;
}

main().catch((error) => {
  console.error(`Migration failed: ${error.message}`);
  process.exitCode = 1;
});
