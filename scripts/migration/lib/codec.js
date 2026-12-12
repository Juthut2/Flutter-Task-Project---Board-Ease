import {
  DocumentReference,
  GeoPoint,
  Timestamp,
} from 'firebase-admin/firestore';

const TYPE = '__firestoreType';

export function encodeValue(value) {
  if (value === null || value === undefined) return value ?? null;

  if (value instanceof Timestamp) {
    return {
      [TYPE]: 'timestamp',
      seconds: value.seconds,
      nanoseconds: value.nanoseconds,
    };
  }

  if (value instanceof GeoPoint) {
    return {
      [TYPE]: 'geopoint',
      latitude: value.latitude,
      longitude: value.longitude,
    };
  }

  if (value instanceof DocumentReference) {
    return { [TYPE]: 'reference', path: value.path };
  }

  if (Buffer.isBuffer(value) || value instanceof Uint8Array) {
    return {
      [TYPE]: 'bytes',
      base64: Buffer.from(value).toString('base64'),
    };
  }

  if (Array.isArray(value)) {
    return value.map(encodeValue);
  }

  if (typeof value === 'object') {
    const encoded = {};
    for (const [key, item] of Object.entries(value)) {
      encoded[key] = encodeValue(item);
    }
    return encoded;
  }

  return value;
}

export function decodeValue(value, db) {
  if (value === null || value === undefined) return value ?? null;

  if (Array.isArray(value)) {
    return value.map((item) => decodeValue(item, db));
  }

  if (typeof value === 'object' && value[TYPE]) {
    switch (value[TYPE]) {
      case 'timestamp':
        return new Timestamp(value.seconds, value.nanoseconds);
      case 'geopoint':
        return new GeoPoint(value.latitude, value.longitude);
      case 'reference':
        return db.doc(value.path);
      case 'bytes':
        return Buffer.from(value.base64, 'base64');
      default:
        throw new Error(`Unknown Firestore type in backup: ${value[TYPE]}`);
    }
  }

  if (typeof value === 'object') {
    const decoded = {};
    for (const [key, item] of Object.entries(value)) {
      decoded[key] = decodeValue(item, db);
    }
    return decoded;
  }

  return value;
}

export function encodeDocument(document) {
  return {
    id: document.id,
    path: document.path,
    data: encodeValue(document.data),
  };
}
