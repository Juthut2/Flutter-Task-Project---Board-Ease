import fs from 'node:fs';
import path from 'node:path';

import { decodeValue } from './lib/codec.js';
import { readJson } from './lib/data.js';
import { initAdmin } from './lib/credentials.js';
import { BACKUPS_DIR } from './lib/paths.js';

function parseArgs(argv) {
  const options = {
    from: null,
    apply: false,
    merge: false,
    only: null,
  };

  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--from') {
      options.from = argv[index + 1];
      index += 1;
    } else if (arg === '--apply') {
      options.apply = true;
    } else if (arg === '--merge') {
      options.merge = true;
    } else if (arg === '--only') {
      options.only = new Set(
        String(argv[index + 1] || '')
          .split(',')
          .map((item) => item.trim())
          .filter(Boolean),
      );
      index += 1;
    } else if (arg === '--help' || arg === '-h') {
      console.log(
        'Usage: node restore.js --from <backup-directory> [--apply] [--merge] [--only rooms,payments]',
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }

  if (!options.from) {
    throw new Error(
      'Missing --from <backup-directory>. Use a directory created by backup.js.',
    );
  }

  return options;
}

function resolveBackupDirectory(value) {
  const candidates = [path.resolve(value), path.join(BACKUPS_DIR, value)];
  for (const candidate of candidates) {
    if (fs.existsSync(path.join(candidate, 'manifest.json'))) {
      return candidate;
    }
  }
  throw new Error(`No manifest.json found for backup: ${value}`);
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const directory = resolveBackupDirectory(options.from);
  const manifest = readJson(path.join(directory, 'manifest.json'));

  if (manifest.formatVersion !== 1) {
    throw new Error(
      `Unsupported backup format version: ${manifest.formatVersion}`,
    );
  }
  if (!Array.isArray(manifest.collections)) {
    throw new Error('Backup manifest has no collections.');
  }

  const { db, projectId, credentialSource } = initAdmin();
  if (manifest.projectId !== projectId) {
    throw new Error(
      `Backup belongs to project "${manifest.projectId}", but the target is ` +
        `"${projectId}". Refusing to restore across projects.`,
    );
  }

  const selected = manifest.collections.filter(
    (collection) => !options.only || options.only.has(collection.name),
  );
  if (selected.length === 0) {
    throw new Error('No collections selected for restore.');
  }

  let totalDocuments = 0;
  for (const collection of selected) {
    const file = path.join(directory, collection.file);
    if (!fs.existsSync(file)) {
      throw new Error(`Backup file is missing: ${file}`);
    }
    const parsed = readJson(file);
    totalDocuments += parsed.documents.length;
  }

  console.log(
    `Restore ${options.apply ? 'APPLY' : 'DRY RUN'} — project ${projectId}`,
  );
  console.log(`Credential: ${credentialSource}`);
  console.log(`Backup: ${directory}`);
  console.log(
    `Collections: ${selected
      .map((collection) => collection.name)
      .join(', ')}`,
  );
  console.log(`Documents: ${totalDocuments}`);
  console.log(
    options.merge
      ? 'Mode: merge (fields not present in the backup are kept).'
      : 'Mode: replace selected documents (fields not present in the backup are removed).',
  );
  console.log('Extra documents not present in the backup will NOT be deleted.');

  if (!options.apply) {
    console.log('DRY RUN: no writes performed.');
    return;
  }

  const operations = [];
  for (const collection of selected) {
    const parsed = readJson(path.join(directory, collection.file));
    for (const document of parsed.documents) {
      operations.push({
        path: document.path,
        data: decodeValue(document.data, db),
        collection: collection.name,
      });
    }
  }

  let written = 0;
  const failures = [];
  const chunkSize = 400;

  for (let start = 0; start < operations.length; start += chunkSize) {
    const chunk = operations.slice(start, start + chunkSize);
    const batch = db.batch();
    for (const operation of chunk) {
      batch.set(db.doc(operation.path), operation.data, {
        merge: options.merge,
      });
    }
    try {
      await batch.commit();
      written += chunk.length;
    } catch {
      for (const operation of chunk) {
        try {
          await db.doc(operation.path).set(operation.data, {
            merge: options.merge,
          });
          written += 1;
        } catch (error) {
          failures.push({
            path: operation.path,
            message: error instanceof Error ? error.message : String(error),
          });
        }
      }
    }
  }

  // Verify counts for the selected collections.
  const checks = [];
  for (const collection of selected) {
    const parsed = readJson(path.join(directory, collection.file));
    const snapshot = await db.collection(collection.name).get();
    checks.push({
      collection: collection.name,
      backup: parsed.documents.length,
      target: snapshot.size,
      ok: snapshot.size >= parsed.documents.length,
    });
  }

  console.log(`Written: ${written}`);
  console.log(`Failed: ${failures.length}`);
  for (const failure of failures.slice(0, 20)) {
    console.log(`  FAILED ${failure.path}: ${failure.message}`);
  }
  for (const check of checks) {
    console.log(
      `  ${check.ok ? 'OK' : 'CHECK'} ${check.collection}: backup=${check.backup}, target=${check.target}` +
        (check.target > check.backup
          ? ' (target has extra documents; they were not deleted)'
          : ''),
    );
  }

  console.log(
    'Restore complete. Auth accounts are not modified by this script; use "firebase auth:import" if needed.',
  );
  if (failures.length > 0) process.exitCode = 1;
}

main().catch((error) => {
  console.error(`Restore failed: ${error.message}`);
  process.exitCode = 1;
});
