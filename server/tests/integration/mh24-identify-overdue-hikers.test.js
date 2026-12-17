// MH-24 Identify overdue hikers — integration tests (HTTP API + in-memory SQLite + real alert DAO)
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import request from 'supertest';
import {
  createTestContext, freezeTime, addHiker, addEmployee, loginAs,
} from '../helpers/app.js';
import { generateDueAlerts, deliverDueAlertEmails } from '../../services/overdueAlertService.js';

let ctx, marcoUser, marco, staff;

// Hut time 'YYYY-MM-DD HH:MM' in December (UTC+1) as epoch milliseconds
const at = local => Date.parse(`${local.replace(' ', 'T')}:00+01:00`);
const NOW = at('2026-12-01 08:00');

function addHike({ uID = marcoUser.uID, expected_return, departure_time = '2026-11-30 07:00', destination = 'Lake' }) {
  return ctx.hikeDao.insert({ uID, destination, route: 'East ridge', departure_time, expected_return });
}
const thresholdsOf = hID => ctx.db.prepare(
  'SELECT threshold_hours FROM overdue_alerts WHERE hID = ? ORDER BY threshold_hours').all(hID)
  .map(r => r.threshold_hours);
const alertsCount = () => ctx.db.prepare('SELECT COUNT(*) AS n FROM overdue_alerts').get().n;
const emailState = alertId => ctx.db.prepare(
  'SELECT email_state, attempts, next_attempt_at FROM overdue_alerts WHERE alert_id = ?').get(alertId);
const alerts = (agent, query = {}) => agent.get('/api/hikes/alerts').query(query);

beforeEach(async () => {
  freezeTime(); // 1 Dec 2026, 08:00 Europe/Rome
  ctx = createTestContext();
  marcoUser = addHiker(ctx);
  addEmployee(ctx);
  marco = await loginAs(ctx, 'marco@mail.it');
  staff = await loginAs(ctx, 'elena@hut.it');
});
afterEach(() => {
  vi.useRealTimers();
  ctx.db.close();
});

describe('MH-24 which hikes are overdue', () => {
  it('lists the open hikes whose expected return has passed, ordered by expected return', () => {
    const late = addHike({ expected_return: '2026-12-01 05:00' });
    const later = addHike({ expected_return: '2026-12-01 07:30' });
    addHike({ expected_return: '2026-12-01 08:00' }); // due right now: not overdue yet
    addHike({ expected_return: '2026-12-01 12:00' });
    const returned = addHike({ expected_return: '2026-12-01 04:00' });
    ctx.hikeDao.confirmReturn(returned, marcoUser.uID, '2026-12-01 03:00');
    expect(ctx.hikeDao.listOverdue(NOW).map(h => h.hID)).toEqual([late, later]);
  });
});

describe('MH-24 alerts after 2 hours, then every hour up to 6 hours', () => {
  it('does not alert before 2 hours have passed', () => {
    addHike({ expected_return: '2026-12-01 06:01' });
    expect(generateDueAlerts(ctx.alertDao, NOW)).toEqual([]);
  });

  it('alerts exactly 2 hours after the expected return', () => {
    const hID = addHike({ expected_return: '2026-12-01 06:00' });
    const created = generateDueAlerts(ctx.alertDao, NOW);
    expect(created).toHaveLength(1);
    expect(created[0]).toMatchObject({ hID, threshold_hours: 2, email_state: 'pending' });
  });

  it('adds a new alert every hour until 6 hours, then stops', () => {
    const hID = addHike({ expected_return: '2026-12-01 06:00' });
    const counts = [];
    for (let hours = 2; hours <= 9; hours++) {
      generateDueAlerts(ctx.alertDao, at('2026-12-01 06:00') + hours * 3_600_000);
      counts.push(thresholdsOf(hID).length);
    }
    expect(counts).toEqual([1, 2, 3, 4, 5, 5, 5, 5]);
    expect(thresholdsOf(hID)).toEqual([2, 3, 4, 5, 6]);
  });

  it('creates the missed alerts at once when the check runs late', () => {
    const hID = addHike({ expected_return: '2026-12-01 03:30' }); // 4h30 late
    generateDueAlerts(ctx.alertDao, NOW);
    expect(thresholdsOf(hID)).toEqual([2, 3, 4]);
  });

  it('never creates the same alert twice', () => {
    addHike({ expected_return: '2026-12-01 06:00' });
    generateDueAlerts(ctx.alertDao, NOW);
    expect(generateDueAlerts(ctx.alertDao, NOW)).toEqual([]);
    expect(alertsCount()).toBe(1);
  });

  it('stops alerting once the hiker confirms the return', async () => {
    const hID = addHike({ expected_return: '2026-12-01 06:00' });
    generateDueAlerts(ctx.alertDao, NOW);
    expect((await marco.post(`/api/hikes/${hID}/complete`).send({})).status).toBe(200);
    generateDueAlerts(ctx.alertDao, at('2026-12-01 12:00'));
    expect(thresholdsOf(hID)).toEqual([2]);
  });

  it('never alerts for a cancelled hike', async () => {
    const hID = addHike({ departure_time: '2026-12-01 09:00', expected_return: '2026-12-01 10:00' });
    await marco.post(`/api/hikes/${hID}/complete`).send({});
    generateDueAlerts(ctx.alertDao, at('2026-12-01 20:00'));
    expect(alertsCount()).toBe(0);
  });

  it('handles each overdue hike separately', () => {
    const first = addHike({ expected_return: '2026-12-01 06:00' });
    const second = addHike({ expected_return: '2026-12-01 04:00' });
    generateDueAlerts(ctx.alertDao, NOW);
    expect(thresholdsOf(first)).toEqual([2]);
    expect(thresholdsOf(second)).toEqual([2, 3, 4]);
  });
});

describe('GET /api/hikes/alerts', () => {
  it('requires an employee', async () => {
    expect((await request(ctx.app).get('/api/hikes/alerts')).status).toBe(401);
    expect((await alerts(marco)).status).toBe(403);
  });

  it('returns an empty page when there are no alerts', async () => {
    const res = await alerts(staff);
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ alerts: [], nextCursor: 0, hasMore: false });
  });

  it('shows who is overdue, where they went and when they were expected', async () => {
    const hID = addHike({ expected_return: '2026-12-01 06:00', destination: 'Chiaretto Lake' });
    generateDueAlerts(ctx.alertDao, NOW);
    const res = await alerts(staff);
    expect(res.body.alerts).toEqual([expect.objectContaining({
      hID, threshold_hours: 2, hiker_name: 'Marco Bianchi', destination: 'Chiaretto Lake',
      route: 'East ridge', departure_time: '2026-11-30 07:00', expected_return: '2026-12-01 06:00',
      created_at: new Date(NOW).toISOString(),
    })]);
    expect(res.body.nextCursor).toBe(res.body.alerts[0].alert_id);
  });

  it('hides the alerts of a hike once the hiker is back', async () => {
    const hID = addHike({ expected_return: '2026-12-01 06:00' });
    generateDueAlerts(ctx.alertDao, NOW);
    await marco.post(`/api/hikes/${hID}/complete`).send({});
    expect((await alerts(staff)).body.alerts).toEqual([]);
  });

  it('returns only the alerts created after the cursor, for polling', async () => {
    addHike({ expected_return: '2026-12-01 06:00' });
    generateDueAlerts(ctx.alertDao, NOW);
    const first = await alerts(staff);
    expect((await alerts(staff, { after: first.body.nextCursor })).body.alerts).toEqual([]);
    generateDueAlerts(ctx.alertDao, at('2026-12-01 09:00'));
    const next = await alerts(staff, { after: first.body.nextCursor });
    expect(next.body.alerts.map(a => a.threshold_hours)).toEqual([3]);
  });

  it('splits more than 50 alerts into pages', async () => {
    for (let i = 0; i < 11; i++) addHike({ expected_return: '2026-12-01 01:00' });
    generateDueAlerts(ctx.alertDao, NOW); // 7 hours late: 5 alerts each, 55 in total
    const page1 = await alerts(staff);
    expect(page1.body.alerts).toHaveLength(50);
    expect(page1.body.hasMore).toBe(true);
    const page2 = await alerts(staff, { after: page1.body.nextCursor });
    expect(page2.body.alerts).toHaveLength(5);
    expect(page2.body.hasMore).toBe(false);
  });

  it.each(['abc', '-1', '1.5'])('answers 400 for the cursor %s', async after => {
    expect((await alerts(staff, { after })).status).toBe(400);
  });
});

describe('POST /api/hikes/alerts/:id/ack', () => {
  let alertId;
  beforeEach(() => {
    addHike({ expected_return: '2026-12-01 06:00' });
    alertId = generateDueAlerts(ctx.alertDao, NOW)[0].alert_id;
  });
  const ack = (agent, id = alertId, body = {}) => agent.post(`/api/hikes/alerts/${id}/ack`).send(body);

  it('hides the alert from the employee who acknowledged it', async () => {
    expect((await ack(staff)).status).toBe(204);
    expect((await alerts(staff)).body.alerts).toEqual([]);
  });

  it('keeps the alert visible to the other employees', async () => {
    ctx.auth.register({ name: 'Paolo Rossi', email: 'paolo@hut.it', phone: '3335556666', password: 'password123' });
    ctx.db.prepare("UPDATE users SET role = 'employee' WHERE email = 'paolo@hut.it'").run();
    const paolo = await loginAs(ctx, 'paolo@hut.it');
    await ack(staff);
    expect((await alerts(paolo)).body.alerts.map(a => a.alert_id)).toEqual([alertId]);
  });

  it('accepts the same acknowledgement twice', async () => {
    expect((await ack(staff)).status).toBe(204);
    expect((await ack(staff)).status).toBe(204);
  });

  it('still shows the next hourly alert after the previous one was acknowledged', async () => {
    await ack(staff);
    generateDueAlerts(ctx.alertDao, at('2026-12-01 09:00'));
    expect((await alerts(staff)).body.alerts.map(a => a.threshold_hours)).toEqual([3]);
  });

  it('answers 404 for an alert that does not exist', async () => {
    expect((await ack(staff, 999)).status).toBe(404);
  });

  it('answers 400 for a malformed id or a body with fields', async () => {
    expect((await ack(staff, 'abc')).status).toBe(400);
    expect((await ack(staff, alertId, { uID: 1 })).status).toBe(400);
  });

  it('requires an employee', async () => {
    expect((await request(ctx.app).post(`/api/hikes/alerts/${alertId}/ack`).send({})).status).toBe(401);
    expect((await ack(marco)).status).toBe(403);
  });
});

describe('MH-24 emails to the warden', () => {
  const config = { emailEnabled: true, recipient: 'warden@hut.it', claimLeaseMs: 60_000 };
  let alertId;

  function mailReturning(...statuses) {
    const sent = [];
    return {
      sent,
      async send(to, message) {
        sent.push({ to, ...message });
        return { status: statuses.length > 1 ? statuses.shift() : statuses[0] };
      },
    };
  }
  const deliver = (mail, nowMs) => deliverDueAlertEmails(
    { alertDao: ctx.alertDao, hikeDao: ctx.hikeDao, mail, config }, { clock: () => nowMs });

  beforeEach(() => {
    addHike({ expected_return: '2026-12-01 06:00' });
    alertId = generateDueAlerts(ctx.alertDao, NOW)[0].alert_id;
  });

  it('sends one email per alert to the warden and never sends it again', async () => {
    const mail = mailReturning('accepted');
    await deliver(mail, NOW);
    await deliver(mail, NOW + 60_000);
    expect(mail.sent).toHaveLength(1);
    expect(mail.sent[0]).toMatchObject({ to: 'warden@hut.it', subject: expect.stringContaining('overdue (+2h)') });
    expect(emailState(alertId)).toMatchObject({ email_state: 'sent', attempts: 1 });
  });

  it('retries a failed email one minute later, not earlier', async () => {
    const mail = mailReturning('failed', 'accepted');
    await deliver(mail, NOW);
    expect(emailState(alertId)).toMatchObject({
      email_state: 'failed', attempts: 1, next_attempt_at: new Date(NOW + 60_000).toISOString() });
    await deliver(mail, NOW + 30_000);
    expect(mail.sent).toHaveLength(1);
    await deliver(mail, NOW + 60_000);
    expect(mail.sent).toHaveLength(2);
    expect(emailState(alertId).email_state).toBe('sent');
  });

  it('gives up after five failed attempts', async () => {
    const mail = mailReturning('failed');
    let now = NOW;
    for (let i = 0; i < 8; i++) {
      await deliver(mail, now);
      now += 60 * 60_000;
    }
    expect(mail.sent).toHaveLength(5);
    expect(emailState(alertId)).toMatchObject({ email_state: 'failed', attempts: 5, next_attempt_at: null });
  });

  it('does not send the email when the hiker is back before it goes out', async () => {
    const hID = ctx.db.prepare('SELECT hID FROM overdue_alerts WHERE alert_id = ?').get(alertId).hID;
    await marco.post(`/api/hikes/${hID}/complete`).send({});
    const mail = mailReturning('accepted');
    await deliver(mail, NOW);
    expect(mail.sent).toEqual([]);
    expect(emailState(alertId).email_state).toBe('cancelled');
  });

  it('keeps the emails queued while email delivery is disabled', async () => {
    const mail = mailReturning('accepted');
    await deliverDueAlertEmails(
      { alertDao: ctx.alertDao, hikeDao: ctx.hikeDao, mail, config: { emailEnabled: false } },
      { clock: () => NOW });
    expect(mail.sent).toEqual([]);
    expect(emailState(alertId).email_state).toBe('pending');
  });
});

describe('MH-24 safe return after an alert', () => {
  const config = { emailEnabled: true, recipient: 'warden@hut.it', claimLeaseMs: 60_000 };
  const resolutions = (agent = staff, query = {}) => agent.get('/api/hikes/resolutions').query(query);
  const acknowledge = (id, agent = staff, body = {}) =>
    agent.post(`/api/hikes/resolutions/${id}/ack`).send(body);
  const complete = id => marco.post(`/api/hikes/${id}/complete`).send({});
  const deliver = (nowMs = NOW) => deliverDueAlertEmails(
    { alertDao: ctx.alertDao, hikeDao: ctx.hikeDao, mail: ctx.mail, config }, { clock: () => nowMs });
  const returnEmails = () => ctx.mail.sent.filter(m => m.subject.includes('Hiker returned'));
  let hID;

  beforeEach(() => {
    hID = addHike({ expected_return: '2026-12-01 06:00' });
    generateDueAlerts(ctx.alertDao, NOW);
  });

  it('tells the staff that the hiker is back and closes the alert', async () => {
    expect((await resolutions()).body).toEqual({ resolutions: [], nextCursor: 0, hasMore: false });
    await complete(hID);
    const { body } = await resolutions();
    expect(body).toEqual({
      resolutions: [{
        resolution_id: expect.any(Number), type: 'hiker_returned', hID,
        hiker_name: 'Marco Bianchi', destination: 'Lake', returned_at: '2026-12-01 08:00',
      }],
      nextCursor: body.resolutions[0].resolution_id,
      hasMore: false,
    });
    expect((await alerts(staff)).body.alerts).toEqual([]);
    expect((await staff.get('/api/hikes/active')).body).toEqual([]);
  });

  it('creates a single notice even if the return is confirmed twice', async () => {
    await complete(hID);
    await complete(hID);
    expect((await resolutions()).body.resolutions).toHaveLength(1);
  });

  it('creates no notice for a hike that had no alert', async () => {
    await complete(addHike({ expected_return: '2026-12-01 07:30' }));
    expect((await resolutions()).body.resolutions).toEqual([]);
  });

  it('an acknowledged notice is hidden only from that employee', async () => {
    addEmployee(ctx, { name: 'Walter Rossi', email: 'walter@hut.it' });
    const walter = await loginAs(ctx, 'walter@hut.it');
    await complete(hID);
    const id = (await resolutions()).body.nextCursor;
    expect((await acknowledge(id)).status).toBe(204);
    expect((await acknowledge(id)).status).toBe(204);
    expect((await resolutions()).body.resolutions).toEqual([]);
    expect((await resolutions(walter)).body.resolutions).toHaveLength(1);
  });

  it('returns only the notices after the cursor and splits more than 50 into pages', async () => {
    await complete(hID);
    for (let i = 0; i < 50; i++) await complete(createOverdue());
    const first = (await resolutions(staff, { after: 0 })).body;
    expect(first.resolutions).toHaveLength(50);
    expect(first.hasMore).toBe(true);
    const second = (await resolutions(staff, { after: first.nextCursor })).body;
    expect(second.resolutions).toHaveLength(1);
    expect(second.hasMore).toBe(false);
  });

  function createOverdue() {
    const id = addHike({ expected_return: '2026-12-01 06:00' });
    generateDueAlerts(ctx.alertDao, NOW);
    return id;
  }

  it('rejects malformed requests with 400 and unknown notices with 404', async () => {
    expect((await resolutions(staff, { after: 'abc' })).status).toBe(400);
    expect((await resolutions(staff, { page: 2 })).status).toBe(400);
    expect((await acknowledge('abc')).status).toBe(400);
    expect((await acknowledge(1, staff, { seen: true })).status).toBe(400);
    expect((await acknowledge(999)).status).toBe(404);
  });

  it('is reserved to the staff', async () => {
    expect((await resolutions(marco)).status).toBe(403);
    expect((await resolutions(request(ctx.app))).status).toBe(401);
    expect((await acknowledge(1, marco)).status).toBe(403);
  });

  it('sends one "hiker returned" email to the warden who had been alerted', async () => {
    await deliver();
    await complete(hID);
    await deliver();
    await deliver(NOW + 60_000);
    expect(returnEmails()).toEqual([expect.objectContaining({
      to: 'warden@hut.it', subject: `Mountain Hut: Hiker returned (hike #${hID})` })]);
  });

  it('sends no return email when the overdue email had not been sent', async () => {
    await complete(hID);
    await deliver();
    expect(ctx.mail.sent).toEqual([]);
  });

  it('retries a failed return email one minute later', async () => {
    await deliver();
    await complete(hID);
    const { send } = ctx.mail;
    ctx.mail.send = async () => ({ status: 'failed' });
    await deliver();
    ctx.mail.send = send;
    await deliver(NOW + 30_000);
    expect(returnEmails()).toEqual([]);
    await deliver(NOW + 60_000);
    expect(returnEmails()).toHaveLength(1);
  });
});
