// Starts the API inside the Docker container. On the first start it creates the
// database from database/schema.sql + database/seed.sql; later starts reuse it.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';
import { spawn } from 'node:child_process';
import { DateTime } from 'luxon';
import { HUT_ZONE } from '../domain/time.js';
const databaseDir = path.join(path.dirname(fileURLToPath(import.meta.url)), '../../database');
const file = process.env.DB_PATH ?? '/data/mountain_hut.db';
if (!fs.existsSync(file)) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec(fs.readFileSync(path.join(databaseDir, 'schema.sql'), 'utf8'));
  db.exec('PRAGMA foreign_keys = ON');
  db.exec(fs.readFileSync(path.join(databaseDir, 'seed.sql'), 'utf8'));

  // The seed slots are in the past: add a few future slots, so the system can be tried at once.
  // The slot three days ahead is more than 48 hours away, so its bookings can still be changed (MH-06).
  const today = DateTime.now().setZone(HUT_ZONE).startOf('day');
  const futureSlots = [
    { day: 1, start: '12:00', end: '13:00', tables: [4, 4, 6] },
    { day: 1, start: '19:00', end: '20:30', tables: [2, 4, 6, 8] },
    { day: 3, start: '12:00', end: '13:00', tables: [4, 4, 6] },
  ];
  const insertSlot = db.prepare('INSERT INTO timeslots (start_time, end_time) VALUES (?, ?)');
  const insertTable = db.prepare('INSERT INTO slot_tables (tsID, table_no, seats) VALUES (?, ?, ?)');
  const slotIDs = [];
  for (const slot of futureSlots) {
    const date = today.plus({ days: slot.day }).toISODate();
    const tsID = Number(insertSlot.run(`${date} ${slot.start}`, `${date} ${slot.end}`).lastInsertRowid);
    slot.tables.forEach((seats, index) => insertTable.run(tsID, index + 1, seats));
    slotIDs.push(tsID);
  }

  const [lunchTomorrow, dinnerTomorrow, lunchInThreeDays] = slotIDs;
  const bookings = [
    { tsID: lunchTomorrow, uID: null, name: 'Rossi Group', phone: '3335550000', people: 6, createdBy: 1, table: 3 },
    { tsID: dinnerTomorrow, uID: 2, name: 'Marco Bianchi', phone: '3332220000', people: 2, createdBy: null, table: 1 },
    { tsID: lunchInThreeDays, uID: 2, name: 'Marco Bianchi', phone: '3332220000', people: 4, createdBy: null, table: 1,
      requirement: { people: 1, description: 'Vegetarian' } },
  ];
  const insertBooking = db.prepare(`INSERT INTO bookings
    (tsID, uID, contact_name, contact_phone, n_people, created_by) VALUES (?, ?, ?, ?, ?, ?)`);
  const assignTable = db.prepare('INSERT INTO booking_tables (bID, tsID, table_no, seats) VALUES (?, ?, ?, ?)');
  const insertRequirement = db.prepare(
    'INSERT INTO booking_requirements (bID, n_people, description) VALUES (?, ?, ?)');
  for (const { tsID, uID, name, phone, people, createdBy, table, requirement } of bookings) {
    const bID = Number(insertBooking.run(tsID, uID, name, phone, people, createdBy).lastInsertRowid);
    assignTable.run(bID, tsID, table, people);
    if (requirement) insertRequirement.run(bID, requirement.people, requirement.description);
  }

  const now = DateTime.now().setZone(HUT_ZONE);
  const hutTime = time => time.toFormat('yyyy-MM-dd HH:mm');
  const hikes = [
    { uID: 2, destination: 'Rifugio Jervis', route: 'via the old trail',
      departure: now.minus({ hours: 8 }), expectedReturn: now.minus({ minutes: 125 }), partySize: 3,
      waypoints: ['Chiaretto lake', 'Old bridge'],
      participants: [{ name: 'Marco Bianchi', phone: '3332220000' }, { name: 'Anna Russo', phone: '3337770000' }] },
    { uID: 3, destination: 'Monte Granero', route: 'via the north ridge',
      departure: now.minus({ hours: 1 }), expectedReturn: now.plus({ hours: 6 }), partySize: 2,
      waypoints: ['Alpine pasture'], participants: [{ name: 'Sara Verdi', phone: null }] },
  ];
  const insertHike = db.prepare(`INSERT INTO hikes
    (uID, destination, route, departure_time, expected_return, party_size) VALUES (?, ?, ?, ?, ?, ?)`);
  const insertWaypoint = db.prepare('INSERT INTO hike_waypoints (hID, position, name) VALUES (?, ?, ?)');
  const insertParticipant = db.prepare(
    'INSERT INTO hike_participants (hID, position, name, phone) VALUES (?, ?, ?, ?)');
  for (const hike of hikes) {
    const hID = Number(insertHike.run(hike.uID, hike.destination, hike.route,
      hutTime(hike.departure), hutTime(hike.expectedReturn), hike.partySize).lastInsertRowid);
    hike.waypoints.forEach((name, index) => insertWaypoint.run(hID, index + 1, name));
    hike.participants.forEach(({ name, phone }, index) => insertParticipant.run(hID, index + 1, name, phone));
  }

  db.close();
  console.log(`Database created: ${file}`);
}
process.env.DB_PATH = file;

// Mailpit collects the emails sent by the server (SMTP on port 1025, inside the container)
// and shows them in a web inbox on port 8025.
if (process.env.START_MAILPIT === 'true') {
  const mailpit = spawn('/usr/local/bin/mailpit', ['--listen', '0.0.0.0:8025', '--smtp', '127.0.0.1:1025'],
    { stdio: ['ignore', 'ignore', 'inherit'] });
  mailpit.on('error', error => console.error(`Mailpit could not start: ${error.message}`));
  mailpit.on('exit', code => { if (code) console.error(`Mailpit stopped (exit code ${code})`); });
  process.on('exit', () => mailpit.kill());
  console.log('Emails are collected by Mailpit: http://localhost:8025');
}

await import('../index.js');