import { existsSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const path = process.argv[2];
if (!path || !existsSync(path)) {
  throw new Error('Provide the path to an existing SQLite database.');
}

const db = new DatabaseSync(path);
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
