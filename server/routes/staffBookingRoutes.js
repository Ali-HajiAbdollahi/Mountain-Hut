import { Router } from 'express';
import { requireRole } from '../middleware/auth.js';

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

  return router;
}