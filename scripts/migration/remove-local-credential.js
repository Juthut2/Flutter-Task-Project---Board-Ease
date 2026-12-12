import fs from 'node:fs';
import path from 'node:path';

import { SCRIPT_DIR } from './lib/paths.js';

const LOCAL_DIRECTORY = path.join(SCRIPT_DIR, '.local');
const LOCAL_CREDENTIAL_PATH = path.join(
  LOCAL_DIRECTORY,
  'authorized-user.json',
);

if (fs.existsSync(LOCAL_CREDENTIAL_PATH)) {
  fs.rmSync(LOCAL_CREDENTIAL_PATH);
  console.log(`Removed temporary local credential: ${LOCAL_CREDENTIAL_PATH}`);
} else {
  console.log('No temporary local credential found.');
}

try {
  if (fs.existsSync(LOCAL_DIRECTORY) && fs.readdirSync(LOCAL_DIRECTORY).length === 0) {
    fs.rmdirSync(LOCAL_DIRECTORY);
  }
} catch {
  // Leave the directory in place if it is not empty.
}
