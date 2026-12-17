import { isStaff } from '../domain/staffRoles.js';
import { DateTime } from 'luxon';
import { ConflictError, ForbiddenError, NotFoundError } from '../errors.js';
import { hikeInput } from '../domain/hikeInput.js';
import { partyPatch } from '../domain/partyInput.js';
import { isPastExpectedReturn } from '../domain/hikeStatus.js';
import { HUT_ZONE, slotTime } from '../domain/time.js';

export function createHikeService(hikes) {
  return {
    details(hID, user) {
      const hike = hikes.find(hID);
      if (!hike || (!isStaff(user) &&
          !(user?.role === 'hiker' && hike.uID === user.uID))) {
        throw new NotFoundError('Hike not found');
      }
      return hike;
    },

    // Closes the hike at the current hut time. Before departure this cancels the hike
    // (MH-22). Repeating the call returns the hike unchanged.
    complete(hID, user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      return hikes.atomic(() => {
        const hike = hikes.find(hID);
        if (!hike || hike.uID !== user.uID) throw new NotFoundError('Hike not found');
        if (hike.returned_at !== null) return hike;
        const now = DateTime.now().setZone(HUT_ZONE);
        hikes.confirmReturn(hID, user.uID, now.toFormat('yyyy-MM-dd HH:mm'));
        return hikes.find(hID);
      });
    },

    updateParty(hID, body, user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      return hikes.atomic(() => {
        const hike = hikes.find(hID);
        if (!hike || hike.uID !== user.uID) throw new NotFoundError('Hike not found');
        if (hike.returned_at !== null || slotTime(hike.departure_time).toMillis() <= Date.now()) {
          throw new ConflictError('Only future open hikes can be edited');
        }
        hikes.updateParty(hID, partyPatch(body, hike));
        return hikes.find(hID);
      });
    },

    listMine(user) {
      if (user?.role !== 'hiker') throw new ForbiddenError('Hiker account required');
      const nowMs = Date.now();
      return hikes.listOwnedOpen(user.uID).map(hike => ({
        ...hike,
        overdue: isPastExpectedReturn(hike.expected_return, nowMs),
      }));
    },

    listActive(user) {
      if (!isStaff(user)) {
        throw new ForbiddenError('Employee account required');
      }

      const now = DateTime.now().setZone(HUT_ZONE);
      const active = hikes.listActive(now.toFormat('yyyy-MM-dd HH:mm'));
      return active.map(hike => ({
        ...hike,
        overdue: isPastExpectedReturn(hike.expected_return, now.toMillis()),
      }));
    },

    emergencyDetails(hID, user) {
      if (user?.role !== 'warden') throw new ForbiddenError('Warden required');

      // The hiker may have returned since the warden opened the active list.
      const hike = hikes.emergencyDetails(hID);
      if (!hike) throw new NotFoundError('Hike not found');
      if (hike.returned_at !== null || !isPastExpectedReturn(hike.expected_return)) {
        throw new ConflictError('Emergency details are only available for overdue hikes');
      }

      const { hiker } = hike;
      return {
        hID: hike.hID,
        destination: hike.destination,
        route: hike.route,
        departure_time: hike.departure_time,
        expected_return: hike.expected_return,
        overdue: true,
        hiker: {
          uID: hiker.uID, name: hiker.name, email: hiker.email,
          phone: hiker.phone ?? null, notes: hiker.notes ?? null,
        },
        // The hiker's own contacts above; their optional emergency contact apart (MH-25).
        emergency_contact: hike.emergency_contact ?? null,
        waypoints: hike.waypoints,
        party_size: hike.party_size,
        participants: hike.participants,
      };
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
      if (input.party_size !== undefined) hike.party_size = input.party_size;
      if (input.participants !== undefined) {
        return hikes.createWithParty(hike, input.waypoints, input.participants);
      }
      return hikes.atomic(() => {
        const hID = hikes.insert(hike);
        hikes.addWaypoints(hID, input.waypoints);
        return hikes.find(hID);
      }, { registration: hike });
    },
  };
}
