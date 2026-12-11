import { Router } from 'express';
import { query, withTransaction } from '../../db.js';
import { AppError } from '../../errors.js';
import { bodyOf } from '../../lib/fields.js';
import {
  cleanId, cleanRef, cleanChoice, cleanInteger, cleanText, cleanOptionalText, cleanMoney,
} from '../../lib/validate.js';
import { imageUrl } from '../../lib/storage.js';
import {
  OPEN, refundableOf, loadDisputeRow, toDispute, disputeDetails, closedDispute,
} from '../../lib/disputes.js';
import { notifyUser } from '../../lib/notifications.js';

const router = Router();
const PAGE_SIZE = 20;
const STATUSES = ['open', 'awaiting_response', 'under_review', 'resolved', 'rejected'];
const PRIORITIES = ['low', 'medium', 'high'];
const RESOLUTIONS = ['release_to_driver', 'refund_customer', 'split', 'no_financial_action', 'rejected'];

function adminActor(req, reason) {
  return { id: req.user.id, role: 'admin', reason };
}

function baseUrl(req) {
  return `${req.protocol}://${req.get('host')}`;
}

const cents = (value) => Math.round(Number(value) * 100);
const amountText = (value) => (value / 100).toFixed(2);

const LIST_SQL = `SELECT d.*, t.group_id, t.driver_id, s.customer_id,
    c.full_name AS customer_name, c.phone AS customer_phone, c.preferred_language AS customer_language,
    dr.full_name AS driver_name, dr.phone AS driver_phone, dr.preferred_language AS driver_language,
    a.full_name AS assigned_name
  FROM disputes d
  JOIN trips t ON t.id = d.trip_id
  JOIN shipments s ON s.id = d.shipment_id
  JOIN users c ON c.id = s.customer_id
  JOIN users dr ON dr.id = t.driver_id
  LEFT JOIN users a ON a.id = d.assigned_to`;

function toAdminDispute(row) {
  return {
    ...toDispute(row, null),
    customer: {
      id: row.customer_id, name: row.customer_name, phone: row.customer_phone, language: row.customer_language,
    },
    driver: { id: row.driver_id, name: row.driver_name, phone: row.driver_phone, language: row.driver_language },
    priority: row.priority,
    assignedTo: row.assigned_to ? { id: row.assigned_to, name: row.assigned_name } : null,
    overdue: row.status === 'awaiting_response' && new Date(row.response_due_at) < new Date(),
    adminNotes: row.admin_notes,
  };
}

async function lockDispute(client, id) {
  const { rows: [row] } = await client.query('SELECT * FROM disputes WHERE id = $1 FOR UPDATE', [id]);
  if (!row) {
    throw new AppError(404, 'NOT_FOUND', 'Dispute not found');
  }
  if (!OPEN.includes(row.status)) {
    throw closedDispute(row.status);
  }
  return row;
}

async function proofOf(row, url) {
  const [trip, photos, payment, refunds, refundable] = await Promise.all([
    query(
      `SELECT status, delivered_at, cancelled_at, cancellation_party, cancellation_fee, delivery_code_verified_at,
              delivery_code_attempts
       FROM trips WHERE id = $1`,
      [row.trip_id],
    ),
    query('SELECT stage, storage_key FROM trip_photos WHERE trip_id = $1 ORDER BY id', [row.trip_id]),
    query(
      `SELECT method, payer, amount, status FROM payments
       WHERE shipment_id = $1 AND (method = 'wallet' OR collected_on_trip_id = $2)`,
      [row.shipment_id, row.trip_id],
    ),
    query(
      `SELECT r.amount, r.reason_type, r.payment_id IS NULL AS fee, r.dispute_id, r.created_at
       FROM refunds r WHERE r.shipment_id = $1 ORDER BY r.id`,
      [row.shipment_id],
    ),
    refundableOf({ query }, row.trip_id),
  ]);
  const t = trip.rows[0];
  const p = payment.rows[0];
  return {
    tripStatus: t.status,
    deliveredAt: t.delivered_at,
    cancelledAt: t.cancelled_at,
    cancellationParty: t.cancellation_party,
    cancellationFee: t.cancellation_fee,
    deliveryCodeVerifiedAt: t.delivery_code_verified_at,
    deliveryCodeAttempts: t.delivery_code_attempts,
    photos: {
      pickup: photos.rows.filter((x) => x.stage === 'pickup').map((x) => imageUrl(x.storage_key, url)),
      delivery: photos.rows.filter((x) => x.stage === 'delivery').map((x) => imageUrl(x.storage_key, url)),
    },
    payment: p ? { method: p.method, payer: p.payer, amount: p.amount, status: p.status } : null,
    refunds: refunds.rows.map((x) => ({
      amount: x.amount, reasonType: x.reason_type, fee: x.fee, disputeId: x.dispute_id, at: x.created_at,
    })),
    refundable: refundable.total.toFixed(2),
  };
}

async function reply(req, res, id, status = 200) {
  const { rows: [row] } = await query(`${LIST_SQL} WHERE d.id = $1`, [id]);
  if (!row) {
    throw new AppError(404, 'NOT_FOUND', 'Dispute not found');
  }
  res.status(status).json({
    dispute: toAdminDispute(row),
    ...await disputeDetails(row, null, baseUrl(req)),
    proof: await proofOf(row, baseUrl(req)),
  });
}

async function notifyBoth(client, dispute, type, params = {}) {
  const row = await loadDisputeRow(client, dispute.id);
  for (const userId of [row.customer_id, row.driver_id]) {
    await notifyUser(client, userId, type, { shipmentId: row.shipment_id, ...params },
      { disputeId: row.id, tripId: row.trip_id });
  }
}

router.get('/disputes', async (req, res) => {
  const status = req.query.status === undefined ? 'active'
    : cleanChoice(req.query.status, 'status', ['active', 'all', ...STATUSES]);
  const priority = req.query.priority === undefined ? null : cleanChoice(req.query.priority, 'priority', PRIORITIES);
  let assigned = null;
  if (req.query.assignedTo === 'me') {
    assigned = String(req.user.id);
  } else if (req.query.assignedTo !== undefined && req.query.assignedTo !== 'none') {
    assigned = cleanRef(req.query.assignedTo, 'assignedTo');
  }
  const overdue = req.query.overdue === 'true';
  const search = typeof req.query.search === 'string' && req.query.search.trim() ? req.query.search.trim() : null;
  const like = search ? `%${search.replace(/[\\%_]/g, (c) => `\\${c}`)}%` : null;
  const page = req.query.page === undefined ? 1 : cleanInteger(Number(req.query.page), 'page', 1, 100000);
  const statuses = status === 'active' ? OPEN : status === 'all' ? STATUSES : [status];
  const { rows } = await query(
    `SELECT *, count(*) OVER () AS total FROM (${LIST_SQL}) x
     WHERE x.status = ANY($1::text[])
       AND ($2::text IS NULL OR x.priority = $2)
       AND ($3 = false OR x.assigned_to IS NULL)
       AND ($4::bigint IS NULL OR x.assigned_to = $4)
       AND ($5 = false OR (x.status = 'awaiting_response' AND x.response_due_at < now()))
       AND ($6::text IS NULL OR x.id::text = $7 OR x.trip_id::text = $7 OR x.shipment_id::text = $7
            OR x.customer_name ILIKE $6 OR x.customer_phone LIKE $6 OR x.driver_name ILIKE $6 OR x.driver_phone LIKE $6)
     ORDER BY (x.status = ANY($8::text[])) DESC, CASE x.priority WHEN 'high' THEN 0 WHEN 'medium' THEN 1 ELSE 2 END,
              x.created_at, x.id
     LIMIT ${PAGE_SIZE} OFFSET $9`,
    [statuses, priority, req.query.assignedTo === 'none', assigned, overdue, like, search, OPEN,
      (page - 1) * PAGE_SIZE],
  );
  res.json({
    disputes: rows.map(toAdminDispute),
    page,
    pageSize: PAGE_SIZE,
    total: rows.length ? Number(rows[0].total) : 0,
  });
});

router.get('/disputes/:id', async (req, res) => {
  await reply(req, res, cleanId(req.params.id));
});

router.patch('/disputes/:id', async (req, res) => {
  const id = cleanId(req.params.id);
  const body = bodyOf(req);
  const changes = {};
  if (body.status !== undefined) {
    changes.status = cleanChoice(body.status, 'status', ['awaiting_response', 'under_review']);
  }
  if (body.priority !== undefined) {
    changes.priority = cleanChoice(body.priority, 'priority', PRIORITIES);
  }
  if (body.assignedTo !== undefined) {
    changes.assigned_to = body.assignedTo === null ? null
      : body.assignedTo === 'me' ? String(req.user.id) : cleanRef(body.assignedTo, 'assignedTo');
  }
  if (Object.keys(changes).length === 0) {
    throw new AppError(400, 'INVALID_INPUT', 'Nothing to change');
  }
  await withTransaction(adminActor(req), async (client) => {
    const row = await lockDispute(client, id);
    if (changes.assigned_to) {
      const { rows: [admin] } = await client.query("SELECT has_role($1, 'admin') AS ok", [changes.assigned_to]);
      if (!admin.ok) {
        throw new AppError(400, 'INVALID_INPUT', 'assignedTo must be an admin', { field: 'assignedTo' });
      }
    }
    if (changes.status === row.status) {
      delete changes.status;
    }
    const keys = Object.keys(changes);
    if (keys.length > 0) {
      await client.query(
        `UPDATE disputes SET ${keys.map((key, i) => `${key} = $${i + 2}`).join(', ')} WHERE id = $1`,
        [id, ...keys.map((key) => changes[key])],
      );
    }
  });
  await reply(req, res, id);
});

router.post('/disputes/:id/events', async (req, res) => {
  const id = cleanId(req.params.id);
  const body = bodyOf(req);
  const type = cleanChoice(body.type, 'type', ['evidence_requested', 'note_to_parties']);
  const note = cleanText(body.note, 'note', 1000);
  await withTransaction(adminActor(req), async (client) => {
    const row = await lockDispute(client, id);
    await client.query('INSERT INTO dispute_events (dispute_id, event_type, note) VALUES ($1, $2, $3)', [id, type, note]);
    await notifyBoth(client, row, 'dispute_update', { note });
  });
  await reply(req, res, id, 201);
});

router.post('/disputes/:id/resolve', async (req, res) => {
  const id = cleanId(req.params.id);
  const body = bodyOf(req);
  const resolution = cleanChoice(body.resolution, 'resolution', RESOLUTIONS);
  const adminNotes = body.adminNotes === undefined ? null : cleanOptionalText(body.adminNotes, 'adminNotes', 2000);
  const refund = ['refund_customer', 'split'].includes(resolution);
  let customerAmount = null;
  let driverAmount = null;
  let borneBy = null;
  if (refund) {
    customerAmount = cleanMoney(body.customerAmount, 'customerAmount', true);
    borneBy = cleanChoice(body.refundBorneBy, 'refundBorneBy', ['driver', 'platform']);
    if (resolution === 'split') {
      driverAmount = cleanMoney(body.driverAmount, 'driverAmount');
    }
  } else if (body.customerAmount !== undefined || body.refundBorneBy !== undefined) {
    throw new AppError(400, 'INVALID_INPUT', `${resolution} has no refund`, { field: 'customerAmount' });
  }

  await withTransaction(adminActor(req, adminNotes || resolution), async (client) => {
    const row = await lockDispute(client, id);
    const { rows: [trip] } = await client.query(
      'SELECT driver_id FROM trips WHERE id = $1 FOR UPDATE',
      [row.trip_id],
    );
    if (String(row.opened_by) === String(trip.driver_id) && !['no_financial_action', 'rejected'].includes(resolution)) {
      throw new AppError(400, 'INVALID_INPUT', 'A driver dispute is resolved with no_financial_action or rejected',
        { field: 'resolution' });
    }
    const refundable = await refundableOf(client, row.trip_id);
    if (refund && cents(customerAmount) > Math.round(refundable.total * 100)) {
      throw new AppError(400, 'INVALID_INPUT', `customerAmount can be at most ${refundable.total.toFixed(2)}`,
        { field: 'customerAmount', max: refundable.total.toFixed(2) });
    }
    await client.query(
      `UPDATE disputes SET status = $2, resolution = $3, customer_amount = $4, driver_amount = $5,
              refund_borne_by = $6, admin_notes = $7
       WHERE id = $1`,
      [id, resolution === 'rejected' ? 'rejected' : 'resolved', resolution === 'rejected' ? null : resolution,
        customerAmount, driverAmount, borneBy, adminNotes],
    );
    if (refund) {
      const total = cents(customerAmount);
      const fromFee = Math.min(total, Math.round(refundable.feeLeft * 100));
      if (fromFee > 0) {
        await client.query(
          "INSERT INTO refunds (shipment_id, reason_type, dispute_id, amount, note) VALUES ($1, 'dispute', $2, $3, $4)",
          [row.shipment_id, id, amountText(fromFee), 'Cancellation fee back'],
        );
      }
      if (total - fromFee > 0) {
        await client.query(
          `INSERT INTO refunds (payment_id, shipment_id, reason_type, dispute_id, amount, note)
           VALUES ($1, $2, 'dispute', $3, $4, $5)`,
          [refundable.paymentId, row.shipment_id, id, amountText(total - fromFee), adminNotes],
        );
      }
    }
    await notifyBoth(client, row, 'dispute_resolved');
  });
  await reply(req, res, id);
});

export default router;
