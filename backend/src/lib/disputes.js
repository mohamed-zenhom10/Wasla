import { query } from '../db.js';
import { AppError } from '../errors.js';
import { imageUrl } from './storage.js';
import { notifyUser } from './notifications.js';

export const REASONS = {
  customer: ['damaged_items', 'missing_items', 'late_delivery', 'driver_behavior', 'payment_issue', 'other'],
  driver: ['customer_behavior', 'payment_issue', 'other'],
};
export const OPEN = ['open', 'awaiting_response', 'under_review'];

const PARTY_SQL = `SELECT t.id AS trip_id, t.shipment_id, t.group_id, t.status, t.driver_id, s.customer_id,
    COALESCE(t.delivered_at, t.cancelled_at) AS ended_at,
    COALESCE(t.delivered_at, t.cancelled_at) + make_interval(days => ps.dispute_window_days) AS open_until
  FROM trips t JOIN shipments s ON s.id = t.shipment_id CROSS JOIN platform_settings ps`;

export function partyOf(trip, userId) {
  if (String(trip.customer_id) === String(userId)) {
    return 'customer';
  }
  return String(trip.driver_id) === String(userId) ? 'driver' : null;
}

export async function disputeTrip(db, tripId) {
  const { rows: [trip] } = await db.query(`${PARTY_SQL} WHERE t.id = $1`, [tripId]);
  return trip || null;
}

export async function lastTripOf(db, shipmentId) {
  const { rows: [trip] } = await db.query(`${PARTY_SQL} WHERE t.shipment_id = $1 ORDER BY t.id DESC LIMIT 1`,
    [shipmentId]);
  return trip || null;
}

export async function refundableOf(db, tripId) {
  const { rows: [row] } = await db.query(
    `SELECT COALESCE((SELECT p.amount - COALESCE((SELECT SUM(r.amount) FROM refunds r WHERE r.payment_id = p.id), 0)
                      FROM payments p WHERE p.shipment_id = t.shipment_id
                        AND (p.method = 'wallet' OR p.collected_on_trip_id = t.id)), 0) AS payment_left,
            p.id AS payment_id,
            t.cancellation_fee - COALESCE((SELECT SUM(r.amount) FROM refunds r JOIN disputes x ON x.id = r.dispute_id
                                           WHERE r.payment_id IS NULL AND x.trip_id = t.id), 0) AS fee_left
     FROM trips t
     LEFT JOIN payments p ON p.shipment_id = t.shipment_id AND (p.method = 'wallet' OR p.collected_on_trip_id = t.id)
     WHERE t.id = $1`,
    [tripId],
  );
  return {
    paymentId: row.payment_id,
    paymentLeft: Number(row.payment_left),
    feeLeft: Number(row.fee_left),
    total: Number(row.payment_left) + Number(row.fee_left),
  };
}

export async function disputeState(trip, userId) {
  if (!trip) {
    return null;
  }
  const { rows: [current] } = await query(
    'SELECT id, status FROM disputes WHERE trip_id = $1 ORDER BY id DESC LIMIT 1',
    [trip.trip_id],
  );
  const ended = ['delivered', 'cancelled'].includes(trip.status);
  const open = current && OPEN.includes(current.status);
  return {
    tripId: trip.trip_id,
    canOpen: ended && !open && new Date(trip.open_until) > new Date() && partyOf(trip, userId) !== null,
    openUntil: ended ? trip.open_until : null,
    current: current ? { id: current.id, status: current.status } : null,
  };
}

export async function loadDisputeRow(db, id) {
  const { rows: [row] } = await db.query(
    `SELECT d.*, t.group_id, t.driver_id, s.customer_id
     FROM disputes d JOIN trips t ON t.id = d.trip_id JOIN shipments s ON s.id = d.shipment_id
     WHERE d.id = $1`,
    [id],
  );
  return row || null;
}

function sideOf(row, userId) {
  if (userId === null) {
    return 'system';
  }
  if (String(userId) === String(row.customer_id)) {
    return 'customer';
  }
  return String(userId) === String(row.driver_id) ? 'driver' : 'support';
}

export function toDispute(row, viewerId) {
  const opener = sideOf(row, row.opened_by);
  const viewer = viewerId === null ? null : sideOf(row, viewerId);
  return {
    id: row.id,
    tripId: row.trip_id,
    shipmentId: row.shipment_id,
    groupId: row.group_id,
    openedBy: opener,
    mine: viewer === opener,
    reason: row.reason,
    description: row.description,
    requestedResolution: row.requested_resolution,
    requestedAmount: row.requested_amount,
    status: row.status,
    responseDueAt: row.response_due_at,
    response: row.respondent_statement ? { statement: row.respondent_statement, at: row.responded_at } : null,
    canRespond: viewer !== null && viewer !== 'support' && viewer !== opener && !row.respondent_statement
      && OPEN.includes(row.status),
    resolution: row.status === 'rejected' ? 'rejected' : row.resolution,
    customerAmount: row.customer_amount,
    driverAmount: row.driver_amount,
    refundBorneBy: row.refund_borne_by,
    resolvedAt: row.resolved_at,
    createdAt: row.created_at,
  };
}

export async function disputeDetails(row, viewerId, baseUrl) {
  const [evidence, events] = await Promise.all([
    query('SELECT * FROM dispute_evidence WHERE dispute_id = $1 ORDER BY id', [row.id]),
    query('SELECT * FROM dispute_events WHERE dispute_id = $1 ORDER BY id', [row.id]),
  ]);
  return {
    evidence: evidence.rows.map((e) => ({
      id: e.id,
      url: imageUrl(e.storage_key, baseUrl),
      from: sideOf(row, e.uploaded_by),
      mine: viewerId !== null && String(e.uploaded_by) === String(viewerId),
      uploadedAt: e.uploaded_at,
    })),
    timeline: events.rows.map((e) => ({
      type: e.event_type,
      from: e.from_status,
      to: e.to_status,
      note: e.note === null && e.to_status === 'rejected' ? 'rejected' : e.note,
      by: sideOf(row, e.actor_id),
      at: e.created_at,
    })),
  };
}

export function closedDispute(status) {
  return new AppError(409, 'DISPUTE_CLOSED', `The dispute is ${status}`, { status });
}

export async function remindDisputes(client) {
  const { rows } = await client.query(
    `SELECT d.id, d.trip_id, d.shipment_id, d.opened_by, t.driver_id, s.customer_id
     FROM disputes d JOIN trips t ON t.id = d.trip_id JOIN shipments s ON s.id = d.shipment_id
     WHERE d.status = 'awaiting_response' AND d.respondent_statement IS NULL
       AND d.response_due_at > now() AND d.response_due_at <= now() + interval '6 hours'
       AND NOT EXISTS (SELECT 1 FROM notifications n
                       WHERE n.type = 'dispute_reminder' AND n.data->>'disputeId' = d.id::text)
     FOR UPDATE OF d`,
  );
  for (const row of rows) {
    const respondent = String(row.opened_by) === String(row.customer_id) ? row.driver_id : row.customer_id;
    await notifyUser(client, respondent, 'dispute_reminder', { shipmentId: row.shipment_id },
      { disputeId: row.id, tripId: row.trip_id });
  }
}
