const MAX_TIMER_MS = 2_147_483_647;
const EMAIL = /^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$/;

function readMilliseconds(value, fallback, name) {
  const milliseconds = Number(value?.trim() || fallback);
  if (!Number.isInteger(milliseconds) || milliseconds < 1 || milliseconds > MAX_TIMER_MS) {
    throw new Error(`${name} must be an integer between 1 and ${MAX_TIMER_MS}`);
  }
  return milliseconds;
}

export function readOverdueAlertConfig(env = process.env) {
  const intervalMs = readMilliseconds(
    env.OVERDUE_CHECK_INTERVAL_MS, 60_000, 'OVERDUE_CHECK_INTERVAL_MS',
  );
  const emailSetting = env.OVERDUE_EMAIL_ENABLED ?? 'false';
  if (!['true', 'false'].includes(emailSetting)) {
    throw new Error('OVERDUE_EMAIL_ENABLED must be true or false');
  }
  const emailEnabled = emailSetting === 'true' && env.MAIL_MODE === 'smtp';
  if (!emailEnabled) return { intervalMs, emailEnabled };

  const recipient = env.OVERDUE_WARDEN_EMAIL?.trim();
  if (!recipient || !EMAIL.test(recipient)) {
    throw new Error('OVERDUE_WARDEN_EMAIL must be a single valid email address');
  }
  const sendTimeoutMs = readMilliseconds(env.MAIL_SEND_TIMEOUT_MS, 8_000, 'MAIL_SEND_TIMEOUT_MS');
  return { intervalMs, emailEnabled, recipient, claimLeaseMs: Math.max(60_000, sendTimeoutMs + 10_000) };
}
