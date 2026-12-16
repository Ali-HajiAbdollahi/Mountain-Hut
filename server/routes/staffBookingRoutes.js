import { Router } from 'express';
import { pathId } from '../domain/validation.js';
import { notifyStaffChange } from '../services/staffNotificationService.js';
import { requireRole, requireWarden } from '../middleware/auth.js';

export function createStaffBookingRouter(service) {
  const router = Router();

  // Employees and wardens share the staff operations.
  router.use(requireRole('employee'));

  router.get('/hikers', (req, res) => {
    const hikers = service.searchHikers(req.query.query, req.user);
    res.json({ hikers });
  });

  router.get('/bookings', (req, res) => {
    res.json(service.listForStaff(req.query, req.user));
  });

  router.post('/bookings', (req, res) => {
    const { booking, generatedPassword } = service.create(req.body, req.user);

    res
      .location(`/api/bookings/${booking.bID}`)
      .status(201)
      .json({
        booking,
        ...(generatedPassword ? { generatedPassword } : {}),
      });
  });

  router.post('/bookings/:id/cancel', requireWarden, async (req, res) => {
    const change = service.cancelAsWarden(pathId(req.params.id), req.body ?? {}, req.user);
    const notification = await notifyStaffChange(req.app.locals.mail, service, change);
    res.json({ booking: change.saved, notification });
  });

  router.patch('/bookings/:id', async (req, res) => {
    const change = service.updateForStaff(pathId(req.params.id), req.body, req.user);
    const notification = await notifyStaffChange(req.app.locals.mail, service, change);
    res.json({ booking: change.saved, notification });
  });

  return router;
}