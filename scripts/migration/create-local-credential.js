import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

import { ensureDirectory } from './lib/data.js';
import { SCRIPT_DIR } from './lib/paths.js';

const CLI_CONFIG_PATH = path.join(
  os.homedir(),
  '.config',
  'configstore',
  'firebase-tools.json',
);

const LOCAL_DIRECTORY = path.join(SCRIPT_DIR, '.local');
const LOCAL_CREDENTIAL_PATH = path.join(
  LOCAL_DIRECTORY,
  'authorized-user.json',
);

// Public OAuth client shipped with firebase-tools; not a user secret.
const CLI_CLIENT_ID =
  '563584335869-fgrhgmd47bqnekij5i8b5pr03ho849e6.apps.googleusercontent.com';
const CLI_CLIENT_SECRET = 'j9iVZfS8kkCEFUPaAeJV0sAi';

function readCliRefreshToken() {
  if (!fs.existsSync(CLI_CONFIG_PATH)) return null;
  try {
    const config = JSON.parse(fs.readFileSync(CLI_CONFIG_PATH, 'utf8'));
    return (
      config?.tokens?.refresh_token ||
      config?.user?.tokens?.refresh_token ||
      null
    );
  } catch {
    return null;
  }
}

function main() {
  const explicit = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (explicit && fs.existsSync(explicit)) {
    const parsed = JSON.parse(fs.readFileSync(explicit, 'utf8'));
    if (parsed.type === 'service_account' || parsed.private_key) {
      console.log(
        `GOOGLE_APPLICATION_CREDENTIALS already points to a service account: ${path.resolve(explicit)}`,
      );
      console.log('No temporary local credential is needed.');
      return;
    }
  }

  const refreshToken =
    process.env.FIREBASE_REFRESH_TOKEN || readCliRefreshToken();
  if (!refreshToken) {
    throw new Error(
      'No Firebase CLI refresh token found. Run "firebase login" first, or ' +
        'set FIREBASE_REFRESH_TOKEN.',
    );
  }

  ensureDirectory(LOCAL_DIRECTORY);
  const credential = {
    type: 'authorized_user',
    client_id: CLI_CLIENT_ID,
    client_secret: CLI_CLIENT_SECRET,
    refresh_token: refreshToken,
  };

  fs.writeFileSync(
    LOCAL_CREDENTIAL_PATH,
    `${JSON.stringify(credential, null, 2)}\n`,
    { mode: 0o600 },
  );

  console.log(`Temporary local ADC created: ${LOCAL_CREDENTIAL_PATH}`);
  console.log(
    'It is gitignored and contains a refresh token. Delete it with ' +
      '"npm run credential:remove" when migration work is finished.',
  );
}

try {
  main();
} catch (error) {
  console.error(`Credential setup failed: ${error.message}`);
  process.exitCode = 1;
}
