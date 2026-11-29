import { DateTime } from 'luxon';
import { ForbiddenError, NotFoundError, ConflictError } from '../errors.js';
import { hikeInput } from '../domain/hikeInput.js';
import { HUT_ZONE, slotTime } from '../domain/time.js';

export function createHikeService(hikes) {
  return {
    complete(hID, user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      return hikes.atomic(() => {
        const hike = hikes.find(hID);
        if (!hike || hike.uID !== user.uID) throw new NotFoundError('Hike not found');
        if (hike.returned_at !== null) return hike;
        const now = DateTime.now().setZone(HUT_ZONE);
        if (slotTime(hike.departure_time).toMillis() > now.toMillis()) {
          throw new ConflictError('Hike has not started');
        }
        hikes.confirmReturn(hID, user.uID, now.toFormat('yyyy-MM-dd HH:mm'));
        return hikes.find(hID);
      });
    },

    listMine(user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      return hikes.listOwnedOpen(user.uID);
    },

    listActive(user) {
      if (user?.role !== 'employee') {
        throw new ForbiddenError('Employee account required');
      }

      const now = DateTime.now()
        .setZone(HUT_ZONE)
        .toFormat('yyyy-MM-dd HH:mm');

      return hikes.listActive(now);
    },

    create(body, user) {
      if (user?.role !== 'hiker') {
        throw new ForbiddenError('Hiker account required');
      }

      const input = hikeInput(body);

      const hike = {
        uID: user.uID,
        destination: input.destination,
        route: input.route,
        departure_time: input.departure_time,
        expected_return: input.expected_return,
      };
      if (input.participants !== undefined) {
        return hikes.createWithParty(hike, input.waypoints, input.participants);
      }
      return hikes.atomic(() => {
        const hID = hikes.insert(hike);
        hikes.addWaypoints(hID, input.waypoints);
        return hikes.find(hID);
      });
    },
  };
}
import { DateTime } from 'luxon';
import { ForbiddenError, NotFoundError, ConflictError } from '../errors.js';
import { hikeInput } from '../domain/hikeInput.js';
import { HUT_ZONE, slotTime } from '../domain/time.js';

export function createHikeService(hikes) {
  return {
    details(hID, user) {
      const hike = hikes.find(hID);
      if (!hike || (user?.role !== 'employee' &&
          !(user?.role === 'hiker' && hike.uID === user.uID))) {
        throw new NotFoundError('Hike not found');
      }
      return hike;
    },

    complete(hID, user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      return hikes.atomic(() => {
        const hike = hikes.find(hID);
        if (!hike || hike.uID !== user.uID) throw new NotFoundError('Hike not found');
        if (hike.returned_at !== null) return hike;
        const now = DateTime.now().setZone(HUT_ZONE);
        if (slotTime(hike.departure_time).toMillis() > now.toMillis()) {
          throw new ConflictError('Hike has not started');
        }
        hikes.confirmReturn(hID, user.uID, now.toFormat('yyyy-MM-dd HH:mm'));
        return hikes.find(hID);
      });
    },

    listMine(user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      return hikes.listOwnedOpen(user.uID);
    },

    listActive(user) {
      if (user?.role !== 'employee') {
        throw new ForbiddenError('Employee account required');
      }

      const now = DateTime.now()
        .setZone(HUT_ZONE)
        .toFormat('yyyy-MM-dd HH:mm');

      return hikes.listActive(now);
    },

    create(body, user) {
      if (user?.role !== 'hiker') {
        throw new ForbiddenError('Hiker account required');
      }

      const input = hikeInput(body);

      const hike = {
        uID: user.uID,
        destination: input.destination,
        route: input.route,
        departure_time: input.departure_time,
        expected_return: input.expected_return,
      };
      if (input.participants !== undefined) {
        return hikes.createWithParty(hike, input.waypoints, input.participants);
      }
      return hikes.atomic(() => {
        const hID = hikes.insert(hike);
        hikes.addWaypoints(hID, input.waypoints);
        return hikes.find(hID);
      });
    },
  };
}