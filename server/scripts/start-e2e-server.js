// Starts the real API for the end-to-end tests (client/e2e_test) on a fresh,
// throw-away database built from database/schema.sql + database/seed.sql.
// The development database (database/mountain_hut.db) is never touched.
//
// Usage (from the server folder):  npm run start:e2e
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';
import { DateTime } from 'luxon';
import { HUT_ZONE } from '../domain/time.js';

const databaseDir = path.join(path.dirname(fileURLToPath(import.meta.url)), '../../database');
const file = path.join(os.tmpdir(), 'mountain-hut-e2e.db');

for (const f of [file, `${file}-wal`, `${file}-shm`]) fs.rmSync(f, { force: true });

const db = new DatabaseSync(file);
db.exec(fs.readFileSync(path.join(databaseDir, 'schema.sql'), 'utf8'));
db.exec('PRAGMA foreign_keys = ON');
db.exec(fs.readFileSync(path.join(databaseDir, 'seed.sql'), 'utf8'));
db.exec(`INSERT INTO users (name, email, phone, role, password, salt)
  SELECT 'Walter Warden', 'warden@hut.it', '3331110001', 'warden', password, salt FROM users WHERE uID = 1`);
db.close();

process.env.DB_PATH = file;
// Works without a .env file; emails are never sent during E2E runs.
process.env.SESSION_SECRET ??= 'e2e-only-session-secret-0123456789abcdef';
process.env.MAIL_MODE = 'disabled';
// Overdue alerts (MH-24) are created within a second instead of a minute.
process.env.OVERDUE_CHECK_INTERVAL_MS ??= '1000';

console.log(`E2E database: ${file}`);
await import('../index.js');

// Test-only helper for MH-24 and MH-25, listening on localhost:3002 and only in this E2E script:
// the API refuses departures in the past, so a hike that is already overdue is written
// directly in the E2E database.  POST /overdue-hikes
// {email, destination, minutesLate, waypoints?: [name], partySize?, participants?: [{name, phone?}]}
const fixtures = new DatabaseSync(file);
fixtures.exec('PRAGMA busy_timeout = 5000');
const userByEmail = fixtures.prepare('SELECT uID FROM users WHERE email = ?');
const insertHike = fixtures.prepare(`INSERT INTO hikes
  (uID, destination, route, departure_time, expected_return, party_size) VALUES (?, ?, ?, ?, ?, ?)`);
const insertWaypoint = fixtures.prepare('INSERT INTO hike_waypoints (hID, position, name) VALUES (?, ?, ?)');
const insertParticipant = fixtures.prepare(
  'INSERT INTO hike_participants (hID, position, name, phone) VALUES (?, ?, ?, ?)');
const hutTime = dt => dt.toFormat('yyyy-MM-dd HH:mm');

http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'content-type');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  if (req.method === 'OPTIONS') return res.writeHead(204).end();
  if (req.method !== 'POST' || req.url !== '/overdue-hikes') return res.writeHead(404).end();
  let body = '';
  req.on('data', chunk => { body += chunk; });
  req.on('end', () => {
    try {
      const { email, destination, minutesLate, waypoints = [], partySize = null, participants = [] } =
        JSON.parse(body);
      const user = userByEmail.get(email);
      if (!user || !Number.isInteger(minutesLate) || minutesLate < 0) return res.writeHead(400).end();
      const expectedReturn = DateTime.now().setZone(HUT_ZONE).minus({ minutes: minutesLate });
      const hID = Number(insertHike.run(user.uID, destination, 'via the old trail',
        hutTime(expectedReturn.minus({ hours: 4 })), hutTime(expectedReturn), partySize).lastInsertRowid);
      waypoints.forEach((name, i) => insertWaypoint.run(hID, i + 1, name));
      participants.forEach((p, i) => insertParticipant.run(hID, i + 1, p.name, p.phone ?? null));
      res.writeHead(201, { 'content-type': 'application/json' }).end(JSON.stringify({ hID }));
    } catch {
      res.writeHead(400).end();
    }
  });
}).listen(3002, 'localhost', () => console.log('E2E fixtures: http://localhost:3002'));
