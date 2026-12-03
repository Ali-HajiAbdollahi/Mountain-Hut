import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';

const localDb = fileURLToPath(new URL('../mountain_hut.db', import.meta.url));
const dockerDb = '/data/mountain_hut.db';
const requested = process.argv[2];
if (!requested) {
  throw new Error('Provide the local or Docker database path.');
}

const target = resolve(requested);
if (target !== localDb && target !== dockerDb) {
  throw new Error('Unsupported database path.');
}
const databasePath = target === localDb ? localDb : dockerDb;
if (!existsSync(databasePath)) {
  throw new Error('The selected database does not exist.');
}

const db = new DatabaseSync(databasePath);
try {
  db.exec('PRAGMA foreign_keys = ON; BEGIN IMMEDIATE;');
  const columns = table => db.prepare(`PRAGMA table_info(${table})`).all().map(row => row.name);
  const hikes = columns('hikes');
  const participants = columns('hike_participants');
  if (!hikes.length || !participants.length) {
    throw new Error('Required hikes and hike_participants tables are missing; apply earlier migrations first.');
  }
  if (!hikes.includes('party_size')) {
    db.exec('ALTER TABLE hikes ADD COLUMN party_size INTEGER CHECK (party_size IS NULL OR (party_size >= 1 AND party_size <= 100))');
  }
  if (!participants.includes('phone')) {
    db.exec('ALTER TABLE hike_participants ADD COLUMN phone TEXT');
  }
  db.exec('COMMIT');
  console.log('Migration 017 applied.');
} catch (error) {
  if (db.isTransaction) db.exec('ROLLBACK');
  throw error;
} finally {
  db.close();
}
