import { openDb } from './db.js';
import { createApp } from './app.js';
import { createBookingDao } from './dao/bookingDao.js';
import { createSlotDao } from './dao/slotDao.js';
import { createBookingService } from './services/bookingService.js';
import { createBookingRouter } from './routes/bookingRoutes.js';
import { createMailService } from './services/mailService.js';
import { createBookingChangeService } from './services/bookingChangeService.js';
import { createUserDao } from './dao/userDao.js';
import { createAuthService } from './services/authService.js';
import { createStaffBookingService } from './services/staffBookingService.js';
import { createStaffBookingRouter } from './routes/staffBookingRoutes.js';
import { createHikeDao } from './dao/hikeDao.js';
import { createOverdueAlertDao } from './dao/overdueAlertDao.js';
import { createHikeService } from './services/hikeService.js';
import { createHikeRouter } from './routes/hikeRoutes.js';
import { readOverdueAlertConfig } from './services/overdueAlertConfig.js';
import { deliverDueAlertEmails, generateDueAlerts } from './services/overdueAlertService.js';
import { startOverdueAlertScheduler } from './services/overdueAlertScheduler.js';

const overdueConfig = readOverdueAlertConfig();
const db = openDb();
db.exec('PRAGMA busy_timeout = 5000');

const bookingDao = createBookingDao(db);
const slotDao = createSlotDao(db);

const service = createBookingService(bookingDao, slotDao);
const changeService = createBookingChangeService(bookingDao, slotDao);
const mail = createMailService();
const bookingRouter = createBookingRouter(
  service,
  mail,
  changeService,
);
const staffUsers = createUserDao(db);
const staffAuth = createAuthService(staffUsers);
const staffService = createStaffBookingService(
  staffUsers,
  bookingDao,
  slotDao,
  staffAuth,
);
const staffBookingRouter = createStaffBookingRouter(staffService);
const hikeDao = createHikeDao(db);
const hikeService = createHikeService(hikeDao);
const alertDao = createOverdueAlertDao(db);
const hikeRouter = createHikeRouter(hikeService, alertDao);
const port = Number(process.env.PORT || 3001);
const server = createApp(db, { bookingRouter, staffBookingRouter, hikeRouter, mail }).listen(port, () => {
  console.log(`API listening on port ${port}`);
});

const overdueScheduler = startOverdueAlertScheduler(async signal => {
  try {
    generateDueAlerts(alertDao);
  } finally {
    await deliverDueAlertEmails({ alertDao, hikeDao, mail, config: overdueConfig }, { signal });
  }
}, overdueConfig.intervalMs);

let shuttingDown = false;
async function shutdown() {
  if (shuttingDown) return;
  shuttingDown = true;
  await Promise.all([
    overdueScheduler.stop(),
    new Promise(resolve => server.close(resolve)),
  ]);
  db.close();
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
