import { Router } from 'express';
import { pathId, onlyKeys } from '../domain/validation.js';
import { NotFoundError } from '../errors.js';
import { requireRole, requireLogin, requireWarden } from '../middleware/auth.js';

export function createHikeRouter(service, alertDao) {
  const router = Router();

  router.post('/', requireRole('hiker'), (req, res) => {
    const hike = service.create(req.body, req.user);
    res.status(201).json({ hike });
  });

  router.get('/mine', requireRole('hiker'), (req, res) => {
    res.json(service.listMine(req.user));
  });

  router.get('/active', requireRole('employee'), (req, res) => {
    res.json(service.listActive(req.user));
  });

  if (alertDao) {
    router.get('/resolutions', requireRole('employee'), (req, res) => {
      onlyKeys(req.query, ['after']);
      const { after } = req.query;
      const cursor = after === undefined || after === '0' ? 0 : pathId(after);
      res.json(alertDao.resolutions.list(req.user.uID, cursor));
    });

    router.post('/resolutions/:id/ack', requireRole('employee'), (req, res) => {
      onlyKeys(req.body ?? {}, []);
      if (!alertDao.resolutions.acknowledge(pathId(req.params.id), req.user.uID)) {
        throw new NotFoundError('Return notice not found');
      }
      res.status(204).end();
    });

    router.get('/alerts', requireRole('employee'), (req, res) => {
      const { after } = req.query;
      const cursor = after === undefined || after === '0' ? 0 : pathId(after);
      res.json(alertDao.listForEmployee(req.user.uID, cursor));
    });

    router.post('/alerts/:id/ack', requireRole('employee'), (req, res) => {
      onlyKeys(req.body ?? {}, []);
      if (!alertDao.acknowledge(pathId(req.params.id), req.user.uID)) {
        throw new NotFoundError('Overdue alert not found');
      }
      res.status(204).end();
    });
  }

  router.patch('/:id/party', requireRole('hiker'), (req, res) => {
    const hike = service.updateParty(pathId(req.params.id), req.body, req.user);
    res.json({ hike });
  });

  router.post('/:id/complete', requireRole('hiker'), (req, res) => {
    onlyKeys(req.body ?? {}, []);
    res.json({ hike: service.complete(pathId(req.params.id), req.user) });
  });

  router.get('/:id/emergency', requireWarden, (req, res) => {
    res.set('Cache-Control', 'no-store');
    res.json(service.emergencyDetails(pathId(req.params.id), req.user));
  });

  router.get('/:id', requireLogin, (req, res) => {
    res.json({ hike: service.details(pathId(req.params.id), req.user) });
  });

  return router;
}