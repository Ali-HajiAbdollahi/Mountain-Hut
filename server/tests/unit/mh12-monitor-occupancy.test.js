// MH-12 Monitor occupancy — unit tests (occupancy router with a fake DAO)
import { describe, it, expect, vi } from 'vitest';
import express from 'express';
import request from 'supertest';
import { createOccupancyRouter } from '../../routes/occupancyRoutes.js';
import { errorHandler } from '../../middleware/errorHandler.js';

const employee = { uID: 1, role: 'employee' };
const hiker = { uID: 2, role: 'hiker' };

const rows = [
  { tsID: 1, start_time: '2026-12-03 12:00', end_time: '2026-12-03 13:00',
    total_capacity: 10, booked_seats: 4, remaining_seats: 6 },
];

function fakeDao(result = rows) {
  return { occupancyInRange: vi.fn(() => result) };
}

// The router mounted on a minimal app, with the given user already signed in
function appFor(dao, user = employee) {
  const app = express();
  app.use((req, res, next) => {
    if (user) req.user = user;
    next();
  });
  app.use('/api/occupancy', createOccupancyRouter(dao));
  app.use(errorHandler);
  return app;
}

const get = (dao, query, user) => request(appFor(dao, user)).get('/api/occupancy').query(query);

describe('GET /api/occupancy — day period', () => {
  it('asks the DAO for the slots starting on that day and returns its rows unchanged', async () => {
    const dao = fakeDao();
    const res = await get(dao, { date: '2026-12-03', period: 'day' });
    expect(res.status).toBe(200);
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-12-03 00:00', '2026-12-04 00:00');
    expect(res.body).toEqual({
      period: 'day', from: '2026-12-03 00:00', to: '2026-12-04 00:00', slots: rows,
    });
  });

  it('uses the day period when no period is given', async () => {
    const dao = fakeDao();
    const res = await get(dao, { date: '2026-12-03' });
    expect(res.body.period).toBe('day');
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-12-03 00:00', '2026-12-04 00:00');
  });

  it('returns an empty list when the DAO finds no slots', async () => {
    const res = await get(fakeDao([]), { date: '2026-12-03' });
    expect(res.status).toBe(200);
    expect(res.body.slots).toEqual([]);
  });

  it('crosses the end of the month and of the year', async () => {
    const dao = fakeDao();
    await get(dao, { date: '2026-12-31' });
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-12-31 00:00', '2027-01-01 00:00');
  });

  it('accepts 29 February in a leap year', async () => {
    const dao = fakeDao();
    const res = await get(dao, { date: '2028-02-29' });
    expect(res.status).toBe(200);
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2028-02-29 00:00', '2028-03-01 00:00');
  });

  it.each([
    ['clocks go back (25 hours)', '2026-10-25', '2026-10-26 00:00'],
    ['clocks go forward (23 hours)', '2026-03-29', '2026-03-30 00:00'],
  ])('covers the whole local day when the %s', async (_, date, to) => {
    const dao = fakeDao();
    await get(dao, { date });
    expect(dao.occupancyInRange).toHaveBeenCalledWith(`${date} 00:00`, to);
  });
});

describe('GET /api/occupancy — week period', () => {
  it.each([
    ['a Friday', '2026-11-27'],
    ['the Monday itself', '2026-11-23'],
    ['the Sunday', '2026-11-29'],
  ])('covers Monday to the next Monday when the date is %s', async (_, date) => {
    const dao = fakeDao();
    const res = await get(dao, { date, period: 'week' });
    expect(res.status).toBe(200);
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-11-23 00:00', '2026-11-30 00:00');
    expect(res.body).toMatchObject({ period: 'week', from: '2026-11-23 00:00', to: '2026-11-30 00:00' });
  });

  it('uses the week that starts in the previous year', async () => {
    const dao = fakeDao();
    await get(dao, { date: '2027-01-01', period: 'week' });
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-12-28 00:00', '2027-01-04 00:00');
  });

  it('keeps local midnight boundaries in the week the clocks go back', async () => {
    const dao = fakeDao();
    await get(dao, { date: '2026-10-28', period: 'week' });
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-10-26 00:00', '2026-11-02 00:00');
  });

  it('keeps local midnight boundaries in the week that contains the clock change', async () => {
    const dao = fakeDao();
    await get(dao, { date: '2026-03-25', period: 'week' });
    expect(dao.occupancyInRange).toHaveBeenCalledWith('2026-03-23 00:00', '2026-03-30 00:00');
  });
});

describe('GET /api/occupancy — invalid requests', () => {
  it.each([
    ['the date is missing', {}],
    ['the date has the wrong format', { date: '03-12-2026' }],
    ['the date does not exist', { date: '2026-02-30' }],
    ['29 February is not in a leap year', { date: '2027-02-29' }],
    ['the period is unknown', { date: '2026-12-03', period: 'month' }],
    ['the period is empty', { date: '2026-12-03', period: '' }],
    ['there is an unexpected field', { date: '2026-12-03', time: '12:00' }],
  ])('answers 400 without reading the DAO when %s', async (_, query) => {
    const dao = fakeDao();
    const res = await get(dao, query);
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(dao.occupancyInRange).not.toHaveBeenCalled();
  });

  it('answers 400 when the date is repeated', async () => {
    const dao = fakeDao();
    const res = await request(appFor(dao)).get('/api/occupancy?date=2026-12-03&date=2026-12-04');
    expect(res.status).toBe(400);
    expect(dao.occupancyInRange).not.toHaveBeenCalled();
  });

  it('answers 400 when the period is repeated', async () => {
    const dao = fakeDao();
    const res = await request(appFor(dao)).get('/api/occupancy?date=2026-12-03&period=day&period=week');
    expect(res.status).toBe(400);
    expect(dao.occupancyInRange).not.toHaveBeenCalled();
  });
});

describe('GET /api/occupancy — access', () => {
  it('answers 401 when nobody is signed in', async () => {
    const dao = fakeDao();
    const res = await get(dao, { date: '2026-12-03' }, null);
    expect(res.status).toBe(401);
    expect(dao.occupancyInRange).not.toHaveBeenCalled();
  });

  it('answers 403 to a hiker', async () => {
    const dao = fakeDao();
    const res = await get(dao, { date: '2026-12-03' }, hiker);
    expect(res.status).toBe(403);
    expect(dao.occupancyInRange).not.toHaveBeenCalled();
  });
});
