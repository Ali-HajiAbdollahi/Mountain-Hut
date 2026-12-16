// MH-24 Identify overdue hikers — unit tests (alert service, email delivery, config, scheduler)
import { describe, it, expect, vi, afterEach } from 'vitest';
import { generateDueAlerts, deliverDueAlertEmails } from '../../services/overdueAlertService.js';
import { readOverdueAlertConfig } from '../../services/overdueAlertConfig.js';
import { startOverdueAlertScheduler } from '../../services/overdueAlertScheduler.js';
import { hikerReturned } from '../../mail/hikerReturned.js';
import { overdueHikeAlert } from '../../mail/overdueHikeAlert.js';

const NOW = Date.parse('2026-12-01T15:00:00Z');
const iso = ms => new Date(ms).toISOString();

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('generateDueAlerts', () => {
  function fakeAlertDao(candidatesByHours, created = (hID, hours) => ({ alert_id: hID * 10 + hours, hID, hours })) {
    return {
      listDueCandidates: vi.fn(hours => candidatesByHours[hours] ?? []),
      createIfDue: vi.fn(created),
    };
  }

  it('checks every threshold, from 2 to 6 hours, with the same time', () => {
    const dao = fakeAlertDao({});
    generateDueAlerts(dao, NOW);
    expect(dao.listDueCandidates.mock.calls).toEqual([[2, NOW], [3, NOW], [4, NOW], [5, NOW], [6, NOW]]);
  });

  it('creates one alert for each hike that reached a threshold', () => {
    const dao = fakeAlertDao({ 2: [{ hID: 1 }, { hID: 2 }], 3: [{ hID: 1 }] });
    const alerts = generateDueAlerts(dao, NOW);
    expect(dao.createIfDue.mock.calls).toEqual([[1, 2, NOW], [2, 2, NOW], [1, 3, NOW]]);
    expect(alerts.map(a => a.alert_id)).toEqual([12, 22, 13]);
  });

  it('leaves out the hikes for which the DAO does not create an alert', () => {
    const dao = fakeAlertDao({ 2: [{ hID: 1 }, { hID: 2 }] }, hID => (hID === 1 ? null : { alert_id: 7 }));
    expect(generateDueAlerts(dao, NOW)).toEqual([{ alert_id: 7 }]);
  });

  it('returns no alerts when no hike is overdue', () => {
    const dao = fakeAlertDao({});
    expect(generateDueAlerts(dao, NOW)).toEqual([]);
    expect(dao.createIfDue).not.toHaveBeenCalled();
  });

  it('uses the current time when no time is given', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(NOW);
    const dao = fakeAlertDao({});
    generateDueAlerts(dao);
    expect(dao.listDueCandidates).toHaveBeenCalledWith(2, NOW);
  });
});

describe('deliverDueAlertEmails', () => {
  const config = { emailEnabled: true, recipient: 'warden@hut.it', claimLeaseMs: 60_000 };
  const openHike = {
    hID: 4, hiker_name: 'Marco Bianchi', destination: 'Chiaretto Lake',
    route: 'East ridge', expected_return: '2026-12-01 14:00',
  };
  const claim = (attempts = 1, alert_id = 1) => ({ alert_id, threshold_hours: 2, attempts, claimed_at: iso(NOW) });

  function setup({ claims = [claim()], hike = openHike, send = async () => ({ status: 'accepted' }) } = {}) {
    const queue = [...claims];
    const alertDao = {
      claimNextEmail: vi.fn(() => queue.shift() ?? null),
      getOpenHikeForEmail: vi.fn(() => hike),
      finishEmail: vi.fn(() => true),
    };
    const hikeDao = { readParty: vi.fn(() => ({ participants: [{ name: 'Marco' }, { name: 'Sara' }] })) };
    const mail = { send: vi.fn(send) };
    return { deps: { alertDao, hikeDao, mail, config }, alertDao, hikeDao, mail };
  }
  const clock = () => NOW;

  it('does nothing when overdue emails are disabled', async () => {
    const { deps, alertDao, mail } = setup();
    await deliverDueAlertEmails({ ...deps, config: { emailEnabled: false } }, { clock });
    expect(alertDao.claimNextEmail).not.toHaveBeenCalled();
    expect(mail.send).not.toHaveBeenCalled();
  });

  it('claims the next email with the lease and the maximum number of attempts', async () => {
    const { deps, alertDao } = setup({ claims: [] });
    await deliverDueAlertEmails(deps, { clock });
    expect(alertDao.claimNextEmail).toHaveBeenCalledWith({
      now: iso(NOW), expiredBefore: iso(NOW - 60_000), maxAttempts: 5,
    });
  });

  it('sends the alert to the warden and marks it as sent', async () => {
    const { deps, alertDao, mail, hikeDao } = setup();
    await deliverDueAlertEmails(deps, { clock });
    expect(hikeDao.readParty).toHaveBeenCalledWith(4);
    expect(mail.send).toHaveBeenCalledWith('warden@hut.it', expect.objectContaining({
      subject: 'Mountain Hut: Hike #4 overdue (+2h)',
    }));
    expect(alertDao.finishEmail).toHaveBeenCalledWith(claim(), { state: 'sent', sentAt: iso(NOW) });
  });

  it('cancels the email when the hike has been closed in the meantime', async () => {
    const { deps, alertDao, mail } = setup({ hike: null });
    await deliverDueAlertEmails(deps, { clock });
    expect(mail.send).not.toHaveBeenCalled();
    expect(alertDao.finishEmail).toHaveBeenCalledWith(claim(), { state: 'cancelled' });
  });

  it.each([
    [1, 1], [2, 5], [3, 15], [4, 30],
  ])('after failed attempt %i retries %i minutes later', async (attempts, minutes) => {
    const { deps, alertDao } = setup({ claims: [claim(attempts)], send: async () => ({ status: 'failed' }) });
    await deliverDueAlertEmails(deps, { clock });
    expect(alertDao.finishEmail).toHaveBeenCalledWith(claim(attempts), {
      state: 'failed', nextAttemptAt: iso(NOW + minutes * 60_000), error: 'Mail delivery failed',
    });
  });

  it('stops retrying after the fifth failed attempt', async () => {
    const { deps, alertDao } = setup({ claims: [claim(5)], send: async () => ({ status: 'failed' }) });
    await deliverDueAlertEmails(deps, { clock });
    expect(alertDao.finishEmail.mock.calls[0][1]).toMatchObject({ state: 'failed', nextAttemptAt: null });
  });

  it('records a disabled mail transport as the reason of the failure', async () => {
    const { deps, alertDao } = setup({ send: async () => ({ status: 'disabled' }) });
    await deliverDueAlertEmails(deps, { clock });
    expect(alertDao.finishEmail.mock.calls[0][1].error).toBe('Mail transport disabled');
  });

  it('records a generic error when sending throws, without exposing its details', async () => {
    const { deps, alertDao } = setup({ send: async () => { throw new Error('SMTP password wrong'); } });
    await deliverDueAlertEmails(deps, { clock });
    expect(alertDao.finishEmail.mock.calls[0][1].error).toBe('Unable to prepare or send hike notification');
  });

  it('handles several queued emails in one check', async () => {
    const { deps, mail, alertDao } = setup({ claims: [claim(1, 1), claim(1, 2), claim(1, 3)] });
    await deliverDueAlertEmails(deps, { clock });
    expect(mail.send).toHaveBeenCalledTimes(3);
    expect(alertDao.claimNextEmail).toHaveBeenCalledTimes(4);
  });

  it('sends at most 20 emails in one check', async () => {
    const { deps, mail } = setup({ claims: Array.from({ length: 25 }, (_, i) => claim(1, i + 1)) });
    await deliverDueAlertEmails(deps, { clock });
    expect(mail.send).toHaveBeenCalledTimes(20);
  });

  it('stops when the check is aborted', async () => {
    const controller = new AbortController();
    const { deps, mail } = setup({
      claims: [claim(1, 1), claim(1, 2)],
      send: async () => { controller.abort(); return { status: 'accepted' }; },
    });
    await deliverDueAlertEmails(deps, { clock, signal: controller.signal });
    expect(mail.send).toHaveBeenCalledTimes(1);
  });
});

describe('readOverdueAlertConfig', () => {
  const smtp = { OVERDUE_EMAIL_ENABLED: 'true', MAIL_MODE: 'smtp', OVERDUE_WARDEN_EMAIL: 'warden@hut.it' };

  it('checks every minute and sends no emails by default', () => {
    expect(readOverdueAlertConfig({})).toEqual({ intervalMs: 60_000, emailEnabled: false });
  });

  it('reads a custom check interval and ignores a blank one', () => {
    expect(readOverdueAlertConfig({ OVERDUE_CHECK_INTERVAL_MS: ' 5000 ' }).intervalMs).toBe(5000);
    expect(readOverdueAlertConfig({ OVERDUE_CHECK_INTERVAL_MS: '  ' }).intervalMs).toBe(60_000);
  });

  it.each(['abc', '0', '-5', '1.5', '2147483648'])('rejects the check interval %s', value => {
    expect(() => readOverdueAlertConfig({ OVERDUE_CHECK_INTERVAL_MS: value }))
      .toThrow('OVERDUE_CHECK_INTERVAL_MS must be an integer');
  });

  it('rejects an email setting that is not true or false', () => {
    expect(() => readOverdueAlertConfig({ OVERDUE_EMAIL_ENABLED: 'yes' }))
      .toThrow('OVERDUE_EMAIL_ENABLED must be true or false');
  });

  it('sends no emails without a real SMTP transport, even if they are enabled', () => {
    expect(readOverdueAlertConfig({ OVERDUE_EMAIL_ENABLED: 'true', MAIL_MODE: 'disabled' }).emailEnabled).toBe(false);
  });

  it('enables the emails with SMTP and a warden address', () => {
    expect(readOverdueAlertConfig({ ...smtp, OVERDUE_WARDEN_EMAIL: ' warden@hut.it ' })).toEqual({
      intervalMs: 60_000, emailEnabled: true, recipient: 'warden@hut.it', claimLeaseMs: 60_000,
    });
  });

  it.each([
    ['missing', undefined],
    ['blank', '  '],
    ['not an email', 'warden'],
    ['two addresses', 'warden@hut.it, boss@hut.it'],
  ])('rejects a warden address that is %s', (_, address) => {
    expect(() => readOverdueAlertConfig({ ...smtp, OVERDUE_WARDEN_EMAIL: address }))
      .toThrow('OVERDUE_WARDEN_EMAIL must be a single valid email address');
  });

  it('keeps the email lease longer than the send timeout', () => {
    expect(readOverdueAlertConfig({ ...smtp, MAIL_SEND_TIMEOUT_MS: '70000' }).claimLeaseMs).toBe(80_000);
    expect(() => readOverdueAlertConfig({ ...smtp, MAIL_SEND_TIMEOUT_MS: 'slow' }))
      .toThrow('MAIL_SEND_TIMEOUT_MS must be an integer');
  });
});

describe('startOverdueAlertScheduler', () => {
  it('runs the first check immediately and then once per interval', async () => {
    vi.useFakeTimers();
    const check = vi.fn(async () => {});
    const scheduler = startOverdueAlertScheduler(check, 60_000);
    await vi.advanceTimersByTimeAsync(0);
    expect(check).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(59_999);
    expect(check).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(1);
    expect(check).toHaveBeenCalledTimes(2);
    await scheduler.stop();
  });

  it('keeps checking after a failed check and logs only an error code', async () => {
    vi.useFakeTimers();
    const log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const check = vi.fn()
      .mockRejectedValueOnce(Object.assign(new Error('secret details'), { code: 'SQLITE_BUSY' }))
      .mockResolvedValue();
    const scheduler = startOverdueAlertScheduler(check, 1000);
    await vi.advanceTimersByTimeAsync(0);
    expect(log).toHaveBeenCalledWith('Overdue alert check failed', { code: 'SQLITE_BUSY' });
    await vi.advanceTimersByTimeAsync(1000);
    expect(check).toHaveBeenCalledTimes(2);
    await scheduler.stop();
  });

  it('stops scheduling checks and aborts the running one when stopped', async () => {
    vi.useFakeTimers();
    let signal;
    const check = vi.fn(async s => { signal = s; });
    const scheduler = startOverdueAlertScheduler(check, 1000);
    await vi.advanceTimersByTimeAsync(0);
    await scheduler.stop();
    expect(signal.aborted).toBe(true);
    await vi.advanceTimersByTimeAsync(5000);
    expect(check).toHaveBeenCalledTimes(1);
  });

  it('waits for the running check before it reports that it has stopped', async () => {
    vi.useFakeTimers();
    let finish;
    const check = vi.fn(() => new Promise(resolve => { finish = resolve; }));
    const scheduler = startOverdueAlertScheduler(check, 1000);
    await vi.advanceTimersByTimeAsync(0);
    let stopped = false;
    const stopping = scheduler.stop().then(() => { stopped = true; });
    await Promise.resolve();
    expect(stopped).toBe(false);
    finish();
    await stopping;
    expect(stopped).toBe(true);
  });
});

describe('overdueHikeAlert email', () => {
  const hike = {
    hID: 4, hiker_name: 'Marco Bianchi', destination: 'Chiaretto Lake',
    route: 'East ridge', expected_return: '2026-12-01 14:00',
  };

  it('tells the warden which hike is overdue, by how long and who is in the party', () => {
    const message = overdueHikeAlert(hike, 3, { participants: [{ name: 'Marco' }, { name: 'Sara' }] });
    expect(message.subject).toBe('Mountain Hut: Hike #4 overdue (+3h)');
    expect(message.text.split('\n')).toEqual([
      'Hike #4 is still open 3 hours after its expected return.',
      'Hiker: Marco Bianchi',
      'Destination: Chiaretto Lake',
      'Expected return: 2026-12-01 14:00 (Europe/Rome)',
      'Route: East ridge',
      'Party: Marco, Sara',
    ]);
  });

  it('leaves out the route and the party when they are not known', () => {
    const text = overdueHikeAlert({ ...hike, route: '' }, 2, { participants: [] }).text;
    expect(text).not.toContain('Route:');
    expect(text).not.toContain('Party:');
  });
});

describe('hikerReturned email', () => {
  it('says who is back, from where and when', () => {
    expect(hikerReturned({
      hID: 4, hiker_name: 'Marco Bianchi', destination: 'Chiaretto Lake', returned_at: '2026-12-01 18:20',
    })).toEqual({
      subject: 'Mountain Hut: Hiker returned (hike #4)',
      text: [
        'The hiker confirmed safe arrival. The emergency is resolved.',
        'Hiker: Marco Bianchi',
        'Destination: Chiaretto Lake',
        'Returned: 2026-12-01 18:20 (Europe/Rome)',
      ].join('\n'),
    });
  });
});
