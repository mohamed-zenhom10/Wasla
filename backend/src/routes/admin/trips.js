import crypto from 'node:crypto';
import { Router } from 'express';
import { query, withTransaction } from '../../db.js';
import { AppError } from '../../errors.js';
import { bodyOf } from '../../lib/fields.js';
import {
  cleanId, cleanRef, cleanChoice, cleanInteger, cleanText,
} from '../../lib/validate.js';
import {
  EXECUTING, FINISHED, TRIP_SQL, toTrip, withPhotos, loadTracking,
} from '../../lib/trips.js';
import { tripReviews } from '../../lib/reviews.js';
import { notifyTrip } from '../../lib/notifications.js';
import { chatCount, readChat } from '../../lib/chat.js';

const router = Router();
const PAGE_SIZE = 20;

function adminActor(req, reason) {
  return { id: req.user.id, role: 'admin', reason };
}

function baseUrl(req) {
  return `${req.protocol}://${req.get('host')}`;
}

router.get('/trips', async (req, res) => {
  const status = req.query.status === undefined ? 'active'
    : cleanChoice(req.query.status, 'status', ['active', 'finished', 'all']);
  const search = typeof req.query.search === 'string' && req.query.search.trim()
    ? req.query.search.trim() : null;
  const like = search ? `%${search.replace(/[\\%_]/g, (c) => `\\${c}`)}%` : null;
  const page = req.query.page === undefined ? 1 : cleanInteger(Number(req.query.page), 'page', 1, 100000);

  const { rows } = await query(
    `SELECT t.id, t.status, t.shipment_id, t.group_id, t.fare_amount, t.planned_start_at, t.started_at,
            t.delivered_at, t.cancelled_at, t.cancellation_party, t.created_at,
            d.id AS driver_id, d.full_name AS driver_name, c.id AS customer_id, c.full_name AS customer_name,
            count(*) OVER () AS total
     FROM trips t
     JOIN users d ON d.id = t.driver_id
     JOIN shipments s ON s.id = t.shipment_id
     JOIN users c ON c.id = s.customer_id
     WHERE ($1 = 'all' OR (t.status = ANY($2::text[])) = ($1 = 'finished'))
       AND ($3::text IS NULL OR t.id::text = $4 OR s.id::text = $4
            OR d.full_name ILIKE $3 OR d.phone LIKE $3 OR c.full_name ILIKE $3 OR c.phone LIKE $3)
     ORDER BY t.created_at DESC, t.id DESC
     LIMIT ${PAGE_SIZE} OFFSET $5`,
    [status, FINISHED, like, search, (page - 1) * PAGE_SIZE],
  );
  res.json({
    trips: rows.map((row) => ({
      id: row.id,
      status: row.status,
      shipmentId: row.shipment_id,
      groupId: row.group_id,
      fareAmount: row.fare_amount,
      driver: { id: row.driver_id, name: row.driver_name },
      customer: { id: row.customer_id, name: row.customer_name },
      plannedStartAt: row.planned_start_at,
      startedAt: row.started_at,
      deliveredAt: row.delivered_at,
      cancelledAt: row.cancelled_at,
      cancellationParty: row.cancellation_party,
      createdAt: row.created_at,
    })),
    page,
    pageSize: PAGE_SIZE,
    total: rows.length ? Number(rows[0].total) : 0,
  });
});

router.get('/map', async (req, res) => {
  const { rows } = await query(
    `SELECT dp.user_id, u.full_name, u.phone, dp.is_online, dp.location_updated_at,
            ST_X(dp.current_location::geometry) AS lng, ST_Y(dp.current_location::geometry) AS lat,
            dp.location_updated_at < now() - make_interval(secs => ps.location_stale_seconds) AS is_stale,
            v.vehicle_type_id, v.plate_number, t.id AS trip_id, t.status AS trip_status, t.shipment_id, t.group_id
     FROM driver_profiles dp
     JOIN users u ON u.id = dp.user_id
     CROSS JOIN platform_settings ps
     LEFT JOIN vehicles v ON v.id = dp.active_vehicle_id
     LEFT JOIN LATERAL (
       SELECT id, status, shipment_id, group_id FROM trips
       WHERE driver_id = dp.user_id AND status = ANY($1::text[])
       ORDER BY id DESC
       LIMIT 1
     ) t ON true
     WHERE dp.current_location IS NOT NULL AND (dp.is_online OR t.id IS NOT NULL)
     ORDER BY dp.user_id`,
    [EXECUTING],
  );
  res.json({
    drivers: rows.map((row) => ({
      id: row.user_id,
      name: row.full_name,
      phone: row.phone,
      online: row.is_online,
      signal: row.is_stale ? 'lost' : 'live',
      location: { lat: Number(row.lat), lng: Number(row.lng), updatedAt: row.location_updated_at },
      vehicle: row.plate_number ? { vehicleTypeId: row.vehicle_type_id, plateNumber: row.plate_number } : null,
      trip: row.trip_id ? {
        id: row.trip_id, status: row.trip_status, shipmentId: row.shipment_id, groupId: row.group_id,
      } : null,
    })),
  });
});

async function loadAdminTrip(id, url) {
  const { rows: [row] } = await query(`${TRIP_SQL} WHERE t.id = $1`, [id]);
  if (!row) {
    throw new AppError(404, 'NOT_FOUND', 'Trip not found');
  }
  const [{ rows: [extra] }, { rows: history }, { rows: path }] = await Promise.all([
    query(
      `SELECT t.driver_id, d.full_name, d.phone, t.vehicle_id, v.vehicle_type_id, v.plate_number, v.make, v.model,
              v.color, t.is_late_cancellation, t.cancellation_fee, t.cancellation_ticket_id, t.commission_amount,
              t.driver_earning_amount
       FROM trips t JOIN users d ON d.id = t.driver_id JOIN vehicles v ON v.id = t.vehicle_id
       WHERE t.id = $1`,
      [id],
    ),
    query(
      `SELECT from_status, to_status, change_source, reason, created_at
       FROM trip_status_history WHERE trip_id = $1 ORDER BY id`,
      [id],
    ),
    query(
      `SELECT ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lng, accuracy_m, recorded_at
       FROM trip_location_points WHERE trip_id = $1 ORDER BY recorded_at, id`,
      [id],
    ),
  ]);
  const trip = await withPhotos(toTrip(row), url);
  return {
    ...trip,
    customer: { name: row.customer_name, phone: row.customer_phone },
    recipient: row.recipient_name ? { name: row.recipient_name, phone: row.recipient_phone } : null,
    driver: { id: extra.driver_id, name: extra.full_name, phone: extra.phone },
    vehicle: {
      id: extra.vehicle_id,
      vehicleTypeId: extra.vehicle_type_id,
      plateNumber: extra.plate_number,
      make: extra.make,
      model: extra.model,
      color: extra.color,
    },
    isLateCancellation: extra.is_late_cancellation,
    cancellationFee: extra.cancellation_fee,
    cancellationTicketId: extra.cancellation_ticket_id,
    finalCommission: extra.commission_amount,
    finalDriverEarning: extra.driver_earning_amount,
    timeline: history.map((h) => ({
      from: h.from_status, to: h.to_status, by: h.change_source, reason: h.reason, at: h.created_at,
    })),
    path: path.map((p) => ({
      lat: Number(p.lat),
      lng: Number(p.lng),
      accuracyM: p.accuracy_m === null ? null : Number(p.accuracy_m),
      at: p.recorded_at,
    })),
    tracking: await loadTracking(row.shipment_id),
    reviews: await tripReviews(id),
    chat: await chatCount('trip', id),
    disputes: (await query(
      'SELECT id, status, reason, opened_by, created_at FROM disputes WHERE trip_id = $1 ORDER BY id',
      [id],
    )).rows.map((d) => ({
      id: d.id, status: d.status, reason: d.reason, openedByDriver: String(d.opened_by) === String(extra.driver_id),
      createdAt: d.created_at,
    })),
    tickets: (await query(
      `SELECT tk.id, tk.category, tk.priority, tk.status, tk.subject, tk.user_role, tk.created_at
       FROM support_tickets tk JOIN trips t ON t.id = tk.trip_id
       WHERE t.id = $1 OR (t.group_id IS NOT NULL AND t.group_id = $2) ORDER BY tk.id`,
      [id, row.group_id],
    )).rows.map((tk) => ({
      id: tk.id, category: tk.category, priority: tk.priority, status: tk.status, subject: tk.subject,
      role: tk.user_role, createdAt: tk.created_at,
    })),
  };
}

async function replyTrip(req, res, id) {
  res.json({ trip: await loadAdminTrip(id, baseUrl(req)) });
}

router.get('/trips/:id', async (req, res) => {
  await replyTrip(req, res, cleanId(req.params.id));
});

router.get('/trips/:id/chat', async (req, res) => {
  const id = cleanId(req.params.id);
  const { rows: [trip] } = await query('SELECT 1 FROM trips WHERE id = $1', [id]);
  if (!trip) {
    throw new AppError(404, 'NOT_FOUND', 'Trip not found');
  }
  res.json(await readChat('trip', id, null, req.query, baseUrl(req)));
});

async function lockTrip(client, id) {
  const { rows: [trip] } = await client.query(
    `SELECT t.id, t.status, t.shipment_id, t.group_id, t.loaded_at, t.delivery_code_attempts,
            t.delivery_code_verified_at, ps.max_delivery_code_attempts, s.delivery_code
     FROM trips t
     JOIN shipments s ON s.id = t.shipment_id
     CROSS JOIN platform_settings ps
     WHERE t.id = $1
     FOR UPDATE OF t`,
    [id],
  );
  if (!trip) {
    throw new AppError(404, 'NOT_FOUND', 'Trip not found');
  }
  return trip;
}

async function wasLoaded(client, trip) {
  if (!trip.group_id) {
    return trip.loaded_at !== null;
  }
  const { rows: [row] } = await client.query(
    `SELECT bool_or(loaded_at IS NOT NULL) AS loaded FROM trips
     WHERE group_id = $1 AND driver_id = (SELECT driver_id FROM trips WHERE id = $2)`,
    [trip.group_id, trip.id],
  );
  return row.loaded === true;
}

async function checkCargoTicket(client, trip, ticketId) {
  if (!ticketId) {
    throw new AppError(409, 'TICKET_REQUIRED',
      'The cargo is loaded: resolve a ticket about this trip saying where the cargo went, then send its ticketId',
      { field: 'ticketId' });
  }
  const { rows: [ticket] } = await client.query(
    `SELECT 1 FROM support_tickets tk JOIN trips tt ON tt.id = tk.trip_id
     WHERE tk.id = $1 AND (tt.id = $2 OR (tt.group_id IS NOT NULL AND tt.group_id = $3))
       AND tk.status IN ('resolved', 'closed') AND tk.cargo_outcome IS NOT NULL
       AND btrim(COALESCE(tk.resolution_note, '')) <> ''`,
    [ticketId, trip.id, trip.group_id],
  );
  if (!ticket) {
    throw new AppError(409, 'TICKET_NOT_RESOLVED',
      'The ticket must be about this trip, resolved, with a resolutionNote and a cargoOutcome', { field: 'ticketId' });
  }
}

router.post('/trips/:id/cancel', async (req, res) => {
  const id = cleanId(req.params.id);
  const body = bodyOf(req);
  const reason = cleanText(body.reason, 'reason', 500);
  const party = body.party === undefined ? 'platform'
    : cleanChoice(body.party, 'party', ['customer', 'driver', 'platform']);
  const ticketId = body.ticketId === undefined || body.ticketId === null ? null : cleanRef(body.ticketId, 'ticketId');
  await withTransaction(adminActor(req, reason), async (client) => {
    const trip = await lockTrip(client, id);
    if (FINISHED.includes(trip.status)) {
      throw new AppError(409, 'TRIP_FINISHED', `The trip is ${trip.status}`, { status: trip.status });
    }
    if (trip.group_id) {
      await client.query(
        "SELECT id FROM trips WHERE group_id = $1 AND status NOT IN ('delivered', 'cancelled') ORDER BY id FOR UPDATE",
        [trip.group_id],
      );
    }
    const loaded = await wasLoaded(client, trip);
    if (loaded) {
      await checkCargoTicket(client, trip, ticketId);
    } else if (ticketId) {
      throw new AppError(400, 'INVALID_INPUT', 'ticketId is only for a trip whose cargo was loaded',
        { field: 'ticketId' });
    }
    const cancel = (tripId) => client.query(
      `UPDATE trips SET status = 'cancelled', cancellation_party = $2, cancellation_reason = $3,
              cancellation_ticket_id = $4
       WHERE id = $1`,
      [tripId, party, reason, ticketId],
    );
    await cancel(id);
    if (trip.group_id) {
      const { rows: left } = await client.query(
        "SELECT id FROM trips WHERE group_id = $1 AND status NOT IN ('delivered', 'cancelled') ORDER BY id",
        [trip.group_id],
      );
      for (const other of left) {
        await cancel(other.id);
      }
    }
    await notifyTrip(client, id, loaded || party === 'customer' ? 'shipment_cancelled_by_admin' : 'searching_again');
    await notifyTrip(client, id, 'trip_cancelled_by_admin');
  });
  await replyTrip(req, res, id);
});

router.post('/trips/:id/new-code', async (req, res) => {
  const id = cleanId(req.params.id);
  await withTransaction(adminActor(req, 'new delivery code'), async (client) => {
    const trip = await lockTrip(client, id);
    if (trip.status !== 'arrived_at_dropoff' || trip.delivery_code_verified_at
        || trip.delivery_code_attempts < trip.max_delivery_code_attempts) {
      throw new AppError(409, 'CODE_NOT_LOCKED', 'A new code is only for a trip whose code tries ran out');
    }
    await client.query('SELECT id FROM shipments WHERE id = $1 FOR UPDATE', [trip.shipment_id]);
    let code = trip.delivery_code;
    while (code === trip.delivery_code) {
      code = String(crypto.randomInt(0, 10000)).padStart(4, '0');
    }
    await client.query('UPDATE shipments SET delivery_code = $2 WHERE id = $1', [trip.shipment_id, code]);
  });
  await replyTrip(req, res, id);
});

export default router;
