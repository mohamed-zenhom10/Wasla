import express, { Router } from 'express';
import { query, withTransaction } from '../db.js';
import { AppError } from '../errors.js';
import { requireAuth } from '../middleware/auth.js';
import { bodyOf } from '../lib/fields.js';
import {
  cleanId, cleanRef, cleanChoice, cleanText, cleanMoney, cleanInteger,
} from '../lib/validate.js';
import {
  IMAGE_TYPES, MAX_IMAGE_MB, readImage, saveImage,
} from '../lib/storage.js';
import {
  REASONS, OPEN, partyOf, disputeTrip, lastTripOf, refundableOf, loadDisputeRow, toDispute, disputeDetails,
  closedDispute,
} from '../lib/disputes.js';
import { notifyUser } from '../lib/notifications.js';

const router = Router();
const PAGE_SIZE = 20;
const MAX_PHOTOS = 10;
const imageBody = express.raw({ type: IMAGE_TYPES, limit: `${MAX_IMAGE_MB}mb` });

router.use(requireAuth);

function baseUrl(req) {
  return `${req.protocol}://${req.get('host')}`;
}

const cents = (value) => Math.round(Number(value) * 100);

async function ownDispute(db, id, userId) {
  const row = await loadDisputeRow(db, id);
  const side = row ? partyOf(row, userId) : null;
  if (!side) {
    throw new AppError(404, 'NOT_FOUND', 'Dispute not found');
  }
  return { row, side };
}

async function reply(req, res, id, status = 200) {
  const row = await loadDisputeRow({ query }, id);
  res.status(status).json({
    dispute: toDispute(row, req.user.id),
    ...await disputeDetails(row, req.user.id, baseUrl(req)),
  });
}

function otherSide(row, side) {
  return side === 'customer' ? row.driver_id : row.customer_id;
}

router.get('/', async (req, res) => {
  const status = req.query.status === undefined ? null : cleanChoice(req.query.status, 'status', ['active', 'done']);
  const page = req.query.page === undefined ? 1 : cleanInteger(Number(req.query.page), 'page', 1, 100000);
  const { rows } = await query(
    `SELECT d.*, t.group_id, t.driver_id, s.customer_id
     FROM disputes d JOIN trips t ON t.id = d.trip_id JOIN shipments s ON s.id = d.shipment_id
     WHERE (s.customer_id = $1 OR t.driver_id = $1)
       AND ($2::text IS NULL OR (d.status = ANY($3::text[])) = ($2 = 'active'))
     ORDER BY d.created_at DESC, d.id DESC
     LIMIT ${PAGE_SIZE + 1} OFFSET $4`,
    [req.user.id, status, OPEN, (page - 1) * PAGE_SIZE],
  );
  res.json({
    disputes: rows.slice(0, PAGE_SIZE).map((row) => toDispute(row, req.user.id)),
    page,
    hasMore: rows.length > PAGE_SIZE,
  });
});

router.post('/', async (req, res) => {
  const body = bodyOf(req);
  if ((body.tripId === undefined) === (body.shipmentId === undefined)) {
    throw new AppError(400, 'INVALID_INPUT', 'Send tripId or shipmentId', { field: 'tripId' });
  }
  const trip = body.tripId !== undefined
    ? await disputeTrip({ query }, cleanRef(body.tripId, 'tripId'))
    : await lastTripOf({ query }, cleanRef(body.shipmentId, 'shipmentId'));
  const side = trip ? partyOf(trip, req.user.id) : null;
  if (!side || (body.shipmentId !== undefined && side !== 'customer')) {
    throw new AppError(404, 'NOT_FOUND', 'Trip not found');
  }
  const reason = cleanChoice(body.reason, 'reason', REASONS[side]);
  const description = cleanText(body.description, 'description', 2000);
  const requested = side === 'driver' || body.requestedResolution === undefined ? 'review'
    : cleanChoice(body.requestedResolution, 'requestedResolution', ['review', 'full_refund', 'partial_refund']);
  const amount = requested === 'partial_refund' ? cleanMoney(body.requestedAmount, 'requestedAmount', true) : null;

  const id = await withTransaction({ id: req.user.id, role: side }, async (client) => {
    await client.query('SELECT id FROM trips WHERE id = $1 FOR UPDATE', [trip.trip_id]);
    const locked = await disputeTrip(client, trip.trip_id);
    if (!['delivered', 'cancelled'].includes(locked.status)) {
      throw new AppError(409, 'TRIP_NOT_ENDED', 'A dispute is opened after the trip is delivered or cancelled');
    }
    if (new Date(locked.open_until) < new Date()) {
      throw new AppError(409, 'DISPUTE_WINDOW_PASSED', 'The time to open a dispute on this trip has passed',
        { openUntil: locked.open_until });
    }
    const { rows: [open] } = await client.query(
      'SELECT id FROM disputes WHERE trip_id = $1 AND status = ANY($2::text[])',
      [trip.trip_id, OPEN],
    );
    if (open) {
      throw new AppError(409, 'DISPUTE_OPEN', 'This trip already has an open dispute', { disputeId: open.id });
    }
    if (amount !== null) {
      const refundable = await refundableOf(client, trip.trip_id);
      if (cents(amount) > Math.round(refundable.total * 100)) {
        throw new AppError(400, 'INVALID_INPUT', `requestedAmount can be at most ${refundable.total.toFixed(2)}`,
          { field: 'requestedAmount', max: refundable.total.toFixed(2) });
      }
    }
    const { rows: [row] } = await client.query(
      `INSERT INTO disputes (trip_id, shipment_id, opened_by, reason, description, requested_resolution, requested_amount)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING id`,
      [trip.trip_id, trip.shipment_id, req.user.id, reason, description, requested, amount],
    );
    await client.query("UPDATE disputes SET status = 'awaiting_response' WHERE id = $1", [row.id]);
    await notifyUser(client, side === 'customer' ? trip.driver_id : trip.customer_id, 'dispute_opened',
      { shipmentId: trip.shipment_id }, { disputeId: row.id, tripId: trip.trip_id });
    return row.id;
  });
  await reply(req, res, id, 201);
});

router.get('/:id', async (req, res) => {
  const id = cleanId(req.params.id);
  await ownDispute({ query }, id, req.user.id);
  await reply(req, res, id);
});

router.post('/:id/response', async (req, res) => {
  const id = cleanId(req.params.id);
  const statement = cleanText(bodyOf(req).statement, 'statement', 2000);
  const { row, side } = await ownDispute({ query }, id, req.user.id);
  await withTransaction({ id: req.user.id, role: side }, async (client) => {
    const { rows: [locked] } = await client.query('SELECT * FROM disputes WHERE id = $1 FOR UPDATE', [id]);
    if (!OPEN.includes(locked.status)) {
      throw closedDispute(locked.status);
    }
    if (String(locked.opened_by) === String(req.user.id)) {
      throw new AppError(403, 'NOT_RESPONDENT', 'The other side of the trip answers the dispute');
    }
    if (locked.respondent_statement) {
      throw new AppError(409, 'ALREADY_RESPONDED', 'The dispute already has an answer');
    }
    await client.query('UPDATE disputes SET respondent_statement = $2 WHERE id = $1', [id, statement]);
    if (locked.status === 'awaiting_response') {
      await client.query("UPDATE disputes SET status = 'under_review' WHERE id = $1", [id]);
    }
    await notifyUser(client, otherSide(row, side), 'dispute_response', { shipmentId: row.shipment_id },
      { disputeId: id, tripId: row.trip_id });
  });
  await reply(req, res, id, 201);
});

router.put('/:id/evidence', imageBody, async (req, res) => {
  const id = cleanId(req.params.id);
  const image = readImage(req);
  const { row, side } = await ownDispute({ query }, id, req.user.id);
  const check = async (client) => {
    const { rows: [locked] } = await client.query('SELECT status FROM disputes WHERE id = $1 FOR UPDATE', [id]);
    if (!OPEN.includes(locked.status)) {
      throw closedDispute(locked.status);
    }
    const { rows: [count] } = await client.query(
      'SELECT count(*)::int AS n FROM dispute_evidence WHERE dispute_id = $1 AND uploaded_by = $2',
      [id, req.user.id],
    );
    if (count.n >= MAX_PHOTOS) {
      throw new AppError(409, 'TOO_MANY_PHOTOS', `You can add at most ${MAX_PHOTOS} photos`);
    }
  };
  await withTransaction(null, check);
  const key = await saveImage(image, `wasla/disputes/${row.id}`);
  await withTransaction({ id: req.user.id, role: side }, async (client) => {
    await check(client);
    await client.query('INSERT INTO dispute_evidence (dispute_id, uploaded_by, storage_key) VALUES ($1, $2, $3)',
      [id, req.user.id, key]);
  });
  await reply(req, res, id, 201);
});

export default router;
