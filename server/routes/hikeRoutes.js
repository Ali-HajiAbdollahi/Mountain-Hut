import { Router } from 'express';
import { pathId, onlyKeys } from '../domain/validation.js';
import { requireRole, requireLogin } from '../middleware/auth.js';

export function createHikeRouter(service) {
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

  router.post('/:id/complete', requireRole('hiker'), (req, res) => {
    onlyKeys(req.body ?? {}, []);
    res.json({ hike: service.complete(pathId(req.params.id), req.user) });
  });

  router.get('/:id', requireLogin, (req, res) => {
    res.json({ hike: service.details(pathId(req.params.id), req.user) });
  });

  return router;
}