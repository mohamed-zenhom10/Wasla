import crypto from 'node:crypto';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { loadTracking } from './trips.js';

const LINK_DAYS = 7;
const TOKEN_PATTERN = /^[A-Za-z0-9_-]{32}$/;

const hashOf = (token) => crypto.createHash('sha256').update(token).digest('hex');

export async function linkState(shipmentId) {
  const { rows: [link] } = await query(
    `SELECT l.expires_at FROM trip_share_links l JOIN trips t ON t.id = l.trip_id
     WHERE t.shipment_id = $1 AND l.revoked_at IS NULL AND l.expires_at > now()
     ORDER BY l.id DESC LIMIT 1`,
    [shipmentId],
  );
  return link ? { active: true, expiresAt: link.expires_at } : { active: false, expiresAt: null };
}

export async function revokeLinks(client, shipmentId) {
  const { rowCount } = await client.query(
    `UPDATE trip_share_links SET revoked_at = now()
     WHERE revoked_at IS NULL AND expires_at > now()
       AND trip_id IN (SELECT id FROM trips WHERE shipment_id = $1)`,
    [shipmentId],
  );
  return rowCount;
}

export async function createLink(client, shipmentId, customerId) {
  const { rows: [trip] } = await client.query(
    `SELECT id FROM trips WHERE shipment_id = $1 AND status NOT IN ('delivered', 'cancelled')
     ORDER BY id DESC LIMIT 1 FOR UPDATE`,
    [shipmentId],
  );
  if (!trip) {
    throw new AppError(409, 'NO_DRIVER_YET', 'The tracking link is made after a driver accepts');
  }
  await revokeLinks(client, shipmentId);
  const token = crypto.randomBytes(24).toString('base64url');
  const { rows: [link] } = await client.query(
    `INSERT INTO trip_share_links (trip_id, token_hash, created_by, expires_at)
     VALUES ($1, $2, $3, now() + make_interval(days => $4)) RETURNING expires_at`,
    [trip.id, hashOf(token), customerId, LINK_DAYS],
  );
  return { token, expiresAt: link.expires_at };
}

function publicStatus(shipmentStatus, tripStatus) {
  if (shipmentStatus === 'delivered') {
    return 'delivered';
  }
  if (shipmentStatus === 'cancelled') {
    return 'cancelled';
  }
  if (!tripStatus) {
    return 'waiting_driver';
  }
  if (['loaded', 'heading_to_dropoff'].includes(tripStatus)) {
    return 'on_the_way';
  }
  return tripStatus === 'arrived_at_dropoff' ? 'arrived' : 'preparing';
}

export async function loadShared(token) {
  if (typeof token !== 'string' || !TOKEN_PATTERN.test(token)) {
    throw new AppError(404, 'NOT_FOUND', 'This link is not valid or it ended');
  }
  const { rows: [link] } = await query(
    `SELECT t.shipment_id, s.group_id, s.delivery_sequence FROM trip_share_links l
     JOIN trips t ON t.id = l.trip_id JOIN shipments s ON s.id = t.shipment_id
     WHERE l.token_hash = $1 AND l.revoked_at IS NULL AND l.expires_at > now()`,
    [hashOf(token)],
  );
  if (!link) {
    throw new AppError(404, 'NOT_FOUND', 'This link is not valid or it ended');
  }
  const tracking = await loadTracking(link.shipment_id);
  const status = publicStatus(tracking.shipmentStatus, tracking.tripStatus);
  const result = {
    status,
    driver: null,
    vehicle: null,
    signal: null,
    location: null,
    distanceM: null,
    atAnotherStop: false,
    updatedAt: new Date().toISOString(),
  };
  if (!['preparing', 'on_the_way', 'arrived'].includes(status)) {
    return result;
  }
  const { rows: [trip] } = await query(
    `SELECT t.group_id, t.driver_id, u.full_name, v.color, vt.name_ar, vt.name_en
     FROM trips t JOIN users u ON u.id = t.driver_id JOIN vehicles v ON v.id = t.vehicle_id
     JOIN vehicle_types vt ON vt.id = v.vehicle_type_id WHERE t.id = $1`,
    [tracking.tripId],
  );
  result.driver = { firstName: trip.full_name.trim().split(/\s+/)[0] };
  result.vehicle = { typeAr: trip.name_ar, typeEn: trip.name_en, color: trip.color };
  if (status === 'preparing') {
    return result;
  }
  if (trip.group_id) {
    const { rows: [other] } = await query(
      `SELECT 1 FROM trips WHERE group_id = $1 AND driver_id = $2 AND id <> $3 AND status = 'arrived_at_dropoff'`,
      [trip.group_id, trip.driver_id, tracking.tripId],
    );
    if (other) {
      result.atAnotherStop = true;
      return result;
    }
  }
  if (tracking.driverLocation) {
    result.signal = tracking.signal;
    result.location = {
      lat: tracking.driverLocation.lat,
      lng: tracking.driverLocation.lng,
      recordedAt: tracking.driverLocation.recordedAt,
    };
    result.distanceM = tracking.distanceToNextStopM;
  }
  return result;
}
