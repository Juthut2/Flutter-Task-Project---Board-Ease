import fs from 'node:fs';
import path from 'node:path';

import { applicationDefault, cert, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

import { SCRIPT_DIR } from './paths.js';

const LOCAL_CREDENTIAL_PATH = path.join(
  SCRIPT_DIR,
  '.local',
  'authorized-user.json',
);

/**
 * Resolve a privileged credential without ever printing token material.
 *
 * Supported:
 *   - A service account key (GOOGLE_APPLICATION_CREDENTIALS)
 *   - An authorized_user ADC file (created by create-local-credential.js)
 *
 * The Firestore Admin SDK rejects arbitrary custom credential objects, so the
 * local file must use Application Default Credentials.
 */
export function resolveCredential() {
  const explicitPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  const credentialPath = explicitPath
    ? path.resolve(explicitPath)
    : fs.existsSync(LOCAL_CREDENTIAL_PATH)
      ? LOCAL_CREDENTIAL_PATH
      : null;

  if (!credentialPath) {
    throw new Error(
      'No privileged credential found. Run "npm run credential:create" to ' +
        'make a temporary local ADC from the Firebase CLI login, or set ' +
        'GOOGLE_APPLICATION_CREDENTIALS to a service account key.',
    );
  }

  if (!fs.existsSync(credentialPath)) {
    throw new Error(
      `GOOGLE_APPLICATION_CREDENTIALS points to a missing file: ${credentialPath}`,
    );
  }

  let parsed;
  try {
    parsed = JSON.parse(fs.readFileSync(credentialPath, 'utf8'));
  } catch {
    throw new Error(
      `Could not parse the credential file at ${credentialPath}.`,
    );
  }

  if (parsed.type === 'authorized_user') {
    // applicationDefault() reads GOOGLE_APPLICATION_CREDENTIALS lazily.
    process.env.GOOGLE_APPLICATION_CREDENTIALS = credentialPath;
    return {
      credential: applicationDefault(),
      source: explicitPath
        ? 'authorized-user-adc'
        : 'temporary-local-authorized-user-adc',
    };
  }

  if (parsed.type === 'service_account' || parsed.private_key) {
    return {
      credential: cert(parsed),
      source: 'service-account',
    };
  }

  throw new Error(
    'Unsupported credential file. Use a service account key or an ' +
      'authorized_user ADC file.',
  );
}

export function initAdmin() {
  const projectId = process.env.FIREBASE_PROJECT_ID || 'board-ease';
  const { credential, source } = resolveCredential();
  const app = initializeApp(
    { credential, projectId },
    `boardease-migration-${Date.now()}`,
  );
  const db = getFirestore(app);
  db.settings({ ignoreUndefinedProperties: true });

  return {
    app,
    db,
    auth: getAuth(app),
    projectId,
    credentialSource: source,
  };
}
