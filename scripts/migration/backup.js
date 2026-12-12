import { execSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

import { encodeDocument } from './lib/codec.js';
import {
  ensureDirectory,
  listRootCollections,
  readTree,
  timestampSlug,
  writeJson,
} from './lib/data.js';
import { initAdmin } from './lib/credentials.js';
import { BACKUPS_DIR, TOOL_VERSION } from './lib/paths.js';

function parseArgs(argv) {
  const options = {
    out: null,
    withAuthExport: false,
  };

  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === '--out') {
      options.out = argv[index + 1];
      index += 1;
    } else if (arg === '--with-auth-export') {
      options.withAuthExport = true;
    } else if (arg === '--help' || arg === '-h') {
      console.log(
        'Usage: node backup.js [--out <directory>] [--with-auth-export]',
      );
      process.exit(0);
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }

  return options;
}

async function exportAuthMetadata(auth) {
  const users = [];
  let pageToken;

  do {
    const page = await auth.listUsers(1000, pageToken);
    for (const user of page.users) {
      users.push({
        uid: user.uid,
        email: user.email ?? null,
        displayName: user.displayName ?? null,
        phoneNumber: user.phoneNumber ?? null,
        disabled: user.disabled,
        emailVerified: user.emailVerified,
        createdAt: user.metadata.creationTime ?? null,
        lastSignInAt: user.metadata.lastSignInTime ?? null,
        providerIds: user.providerData.map((provider) => provider.providerId),
        customClaims: user.customClaims ?? null,
      });
    }
    pageToken = page.pageToken;
  } while (pageToken);

  return users;
}

function quote(value) {
  return `"${String(value).replace(/"/g, '\\"')}"`;
}

function runAuthExport(projectId, authDirectory) {
  const file = path.join(authDirectory, 'firebase-auth-export.json');
  const command =
    `firebase auth:export ${quote(file)} ` +
    `--format=json --project ${quote(projectId)}`;

  try {
    execSync(command, { stdio: 'inherit' });
  } catch {
    console.warn(
      'Warning: full Firebase Auth export failed. Firestore backup is still valid. ' +
        'Run "firebase login --reauth" and rerun the backup if auth hashes are required.',
    );
    return null;
  }

  if (!fs.existsSync(file)) {
    console.warn('Warning: Firebase Auth export file was not created.');
    return null;
  }

  try {
    const parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
    return {
      file: path.relative(authDirectory, file).replaceAll('\\', '/'),
      users: Array.isArray(parsed.users) ? parsed.users.length : 0,
    };
  } catch {
    console.warn('Warning: Firebase Auth export file could not be parsed.');
    return null;
  }
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const { db, auth, projectId, credentialSource } = initAdmin();

  const outputDirectory =
    options.out !== null
      ? path.resolve(options.out)
      : path.join(BACKUPS_DIR, timestampSlug());

  if (fs.existsSync(outputDirectory)) {
    const entries = fs.readdirSync(outputDirectory);
    if (entries.length > 0) {
      throw new Error(
        `Backup directory is not empty: ${outputDirectory}. ` +
          'Choose a new directory with --out.',
      );
    }
  }
  ensureDirectory(outputDirectory);

  const firestoreDirectory = path.join(outputDirectory, 'firestore');
  ensureDirectory(firestoreDirectory);

  const rootCollections = await listRootCollections(db);
  const collections = [];
  let totalDocuments = 0;

  for (const root of rootCollections) {
    const documents = await readTree(db, root);
    const file = path.join(firestoreDirectory, `${root}.json`);

    writeJson(file, {
      formatVersion: 1,
      projectId,
      collection: root,
      exportedAt: new Date().toISOString(),
      count: documents.length,
      documents: documents.map(encodeDocument),
    });

    collections.push({
      name: root,
      file: path.relative(outputDirectory, file).replaceAll('\\', '/'),
      documents: documents.length,
    });
    totalDocuments += documents.length;
  }

  const authDirectory = path.join(outputDirectory, 'auth');
  ensureDirectory(authDirectory);
  const authUsers = await exportAuthMetadata(auth);
  const authMetadataFile = path.join(authDirectory, 'users-metadata.json');
  writeJson(authMetadataFile, {
    formatVersion: 1,
    projectId,
    exportedAt: new Date().toISOString(),
    count: authUsers.length,
    users: authUsers,
  });

  const authExport = options.withAuthExport
    ? runAuthExport(projectId, authDirectory)
    : null;

  const manifest = {
    formatVersion: 1,
    tool: 'boardease-phase0-migration',
    toolVersion: TOOL_VERSION,
    projectId,
    createdAt: new Date().toISOString(),
    credentialSource,
    mode: 'full',
    collections,
    totalDocuments,
    auth: {
      metadataFile: path
        .relative(outputDirectory, authMetadataFile)
        .replaceAll('\\', '/'),
      metadataUsers: authUsers.length,
      fullExport: authExport
        ? {
            file: `auth/${authExport.file}`,
            users: authExport.users,
            containsPasswordHashes: true,
          }
        : null,
    },
    restore: {
      replacesSelectedDocuments: true,
      deletesExtraDocuments: false,
      command:
        'npm run restore:dry -- --from <this directory> ' +
        '(review, then npm run restore:apply -- --from <this directory>)',
    },
  };

  writeJson(path.join(outputDirectory, 'manifest.json'), manifest);

  // Verify the backup files can be parsed and their counts match the manifest.
  let verifiedDocuments = 0;
  for (const collection of collections) {
    const file = path.join(outputDirectory, collection.file);
    const parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
    const count = Array.isArray(parsed.documents)
      ? parsed.documents.length
      : -1;
    if (count !== collection.documents) {
      throw new Error(
        `Backup verification failed for ${collection.name}: ` +
          `manifest ${collection.documents}, file ${count}.`,
      );
    }
    verifiedDocuments += count;
  }
  if (verifiedDocuments !== totalDocuments) {
    throw new Error(
      `Backup verification failed: manifest ${totalDocuments}, files ${verifiedDocuments}.`,
    );
  }

  console.log('Firestore backup complete.');
  console.log(`Project: ${projectId}`);
  console.log(`Credential: ${credentialSource}`);
  console.log(`Directory: ${outputDirectory}`);
  console.log(
    `Collections: ${collections
      .map((collection) => `${collection.name}=${collection.documents}`)
      .join(', ')}`,
  );
  console.log(`Documents verified: ${verifiedDocuments}`);
  console.log(`Auth metadata users: ${authUsers.length}`);
  if (authExport) {
    console.log(
      `Full auth export users: ${authExport.users} (contains password hashes; keep private)`,
    );
  }
  console.log(
    'Review the backup, then run "npm run migrate:dry" before any apply.',
  );
}

main().catch((error) => {
  console.error(`Backup failed: ${error.message}`);
  process.exitCode = 1;
});
