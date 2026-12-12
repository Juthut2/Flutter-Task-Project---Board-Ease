import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { timestampSlug, writeJson } from './data.js';

const LIB_DIR = path.dirname(fileURLToPath(import.meta.url));

export const SCRIPT_DIR = path.dirname(LIB_DIR);
export const BACKUPS_DIR = path.join(SCRIPT_DIR, 'backups');
export const REPORTS_DIR = path.join(SCRIPT_DIR, 'reports');
export const TOOL_VERSION = '1.0.0';

export function writeReport(prefix, data) {
  const file = path.join(REPORTS_DIR, `${prefix}-${timestampSlug()}.json`);
  writeJson(file, data);
  return file;
}
