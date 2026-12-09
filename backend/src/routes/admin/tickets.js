import express, { Router } from 'express';
import { query, withTransaction } from '../../db.js';
import { AppError } from '../../errors.js';
import { bodyOf } from '../../lib/fields.js';
import {
  cleanId, cleanRef, cleanChoice, cleanInteger, cleanText, cleanOptionalText, cleanBoolean,
} from '../../lib/validate.js';
import {
  IMAGE_TYPES, MAX_IMAGE_MB, readImage, saveImage,
} from '../../lib/storage.js';
import {
  CATEGORIES, ACTIVE, MAX_TEXT, TICKET_SQL, readTicketFields, checkLinks, insertTicket, insertMessage, closedTicket,
  toTicket, ticketMessages,
} from '../../lib/tickets.js';
import { notifyUser } from '../../lib/notifications.js';

const router = Router();
const PAGE_SIZE = 20;
const imageBody = express.raw({ type: IMAGE_TYPES, limit: `${MAX_IMAGE_MB}mb` });
const STATUSES = ['open', 'waiting_user', 'resolved', 'closed'];
const PRIORITIES = ['low', 'normal', 'high'];
const OUTCOMES = ['returned_to_sender', 'handed_to_recipient', 'other_documented'];

function adminActor(req, reason) {
  return { id: req.user.id, role: 'admin', reason };
}

function baseUrl(req) {
  return `${req.protocol}://${req.get('host')}`;
}

const LIST_SQL = `SELECT l.*, u.full_name AS user_name, u.phone AS user_phone, a.full_name AS assigned_name,
    (SELECT count(*)::int FROM support_messages m
     WHERE m.ticket_id = l.id AND m.sender_id = l.user_id AND m.read_at IS NULL) AS unread
  FROM (${TICKET_SQL}) l
  JOIN users u ON u.id = l.user_id
  LEFT JOIN users a ON a.id = l.assigned_to`;

function toAdminTicket(row) {
  return {
    ...toTicket(row),
    user: { id: row.user_id, name: row.user_name, phone: row.user_phone },
    assignedTo: row.assigned_to ? { id: row.assigned_to, name: row.assigned_name } : null,
    cargoOutcome: row.cargo_outcome,
    unreadMessages: row.unread,
  };
}

async function lockTicket(client, id) {
  const { rows: [ticket] } = await client.query('SELECT * FROM support_tickets WHERE id = $1 FOR UPDATE', [id]);
  if (!ticket) {
    throw new AppError(404, 'NOT_FOUND', 'Ticket not found');
  }
  if (ticket.status === 'closed') {
    throw closedTicket();
  }
  return ticket;
}

async function reply(req, res, id, status = 200) {
  const { rows: [row] } = await query(`${LIST_SQL} WHERE l.id = $1`, [id]);
  if (!row) {
    throw new AppError(404, 'NOT_FOUND', 'Ticket not found');
  }
  await query('UPDATE support_messages SET read_at = now() WHERE ticket_id = $1 AND sender_id = $2 AND read_at IS NULL',
    [id, row.user_id]);
  const { rows: [user] } = await query('SELECT email, preferred_language FROM users WHERE id = $1', [row.user_id]);
  const { rows: [evidence] } = await query('SELECT id FROM trips WHERE cancellation_ticket_id = $1 LIMIT 1', [id]);
  res.status(status).json({
    ticket: {
      ...toAdminTicket({ ...row, unread: 0 }),
      user: { id: row.user_id, name: row.user_name, phone: row.user_phone, email: user.email,
        language: user.preferred_language },
      cancelledTripId: evidence ? evidence.id : null,
    },
    messages: await ticketMessages(row, true, baseUrl(req)),
  });
}

router.get('/tickets', async (req, res) => {
  const status = req.query.status === undefined ? 'active'
    : cleanChoice(req.query.status, 'status', ['active', 'all', ...STATUSES]);
  const category = req.query.category === undefined ? null
    : cleanChoice(req.query.category, 'category', CATEGORIES);
  const priority = req.query.priority === undefined ? null
    : cleanChoice(req.query.priority, 'priority', PRIORITIES);
  let assigned = null;
  if (req.query.assignedTo === 'me') {
    assigned = String(req.user.id);
  } else if (req.query.assignedTo !== undefined && req.query.assignedTo !== 'none') {
    assigned = cleanRef(req.query.assignedTo, 'assignedTo');
  }
  const search = typeof req.query.search === 'string' && req.query.search.trim() ? req.query.search.trim() : null;
  const like = search ? `%${search.replace(/[\\%_]/g, (c) => `\\${c}`)}%` : null;
  const page = req.query.page === undefined ? 1 : cleanInteger(Number(req.query.page), 'page', 1, 100000);
  const statuses = status === 'active' ? ACTIVE : status === 'all' ? STATUSES : [status];

  const { rows } = await query(
    `SELECT *, count(*) OVER () AS total FROM (${LIST_SQL}) x
     WHERE x.status = ANY($1::text[])
       AND ($2::text IS NULL OR x.category = $2)
       AND ($3::text IS NULL OR x.priority = $3)
       AND ($4 = false OR x.assigned_to IS NULL)
       AND ($5::bigint IS NULL OR x.assigned_to = $5)
       AND ($6::text IS NULL OR x.id::text = $7 OR x.trip_id::text = $7 OR x.shipment_id::text = $7
            OR x.subject ILIKE $6 OR x.user_name ILIKE $6 OR x.user_phone LIKE $6)
     ORDER BY (x.status = ANY($8::text[])) DESC, CASE x.priority WHEN 'high' THEN 0 WHEN 'normal' THEN 1 ELSE 2 END,
              x.created_at, x.id
     LIMIT ${PAGE_SIZE} OFFSET $9`,
    [statuses, category, priority, req.query.assignedTo === 'none', assigned, like, search, ACTIVE,
      (page - 1) * PAGE_SIZE],
  );
  res.json({
    tickets: rows.map(toAdminTicket),
    page,
    pageSize: PAGE_SIZE,
    total: rows.length ? Number(rows[0].total) : 0,
  });
});

router.get('/tickets/:id', async (req, res) => {
  await reply(req, res, cleanId(req.params.id));
});

router.post('/tickets', async (req, res) => {
  const body = bodyOf(req);
  const userId = cleanRef(body.userId, 'userId');
  const role = cleanChoice(body.role, 'role', ['customer', 'driver']);
  const fields = readTicketFields(body);
  const priority = body.priority === undefined ? 'normal' : cleanChoice(body.priority, 'priority', PRIORITIES);
  const id = await withTransaction(adminActor(req), async (client) => {
    const { rows: [user] } = await client.query('SELECT has_role(id, $2) AS ok FROM users WHERE id = $1',
      [userId, role]);
    if (!user) {
      throw new AppError(404, 'NOT_FOUND', 'User not found', { field: 'userId' });
    }
    if (!user.ok) {
      throw new AppError(400, 'INVALID_INPUT', `This user is not a ${role}`, { field: 'role' });
    }
    await checkLinks(client, userId, fields);
    const ticketId = await insertTicket(client, {
      ...fields, userId, role, priority, openedBy: req.user.id,
    });
    await insertMessage(client, ticketId, req.user.id, fields.text);
    await notifyUser(client, userId, 'ticket_opened', { subject: fields.subject }, { ticketId });
    return ticketId;
  });
  await reply(req, res, id, 201);
});

async function addMessage(req, id, text, internal, key) {
  await withTransaction(adminActor(req), async (client) => {
    const ticket = await lockTicket(client, id);
    await insertMessage(client, id, req.user.id, text, key, internal);
    if (!internal) {
      if (ticket.status === 'open') {
        await client.query("UPDATE support_tickets SET status = 'waiting_user' WHERE id = $1", [id]);
      }
      await notifyUser(client, ticket.user_id, 'ticket_reply', { subject: ticket.subject }, { ticketId: id });
    }
  });
}

router.post('/tickets/:id/messages', async (req, res) => {
  const id = cleanId(req.params.id);
  const body = bodyOf(req);
  const text = cleanText(body.text, 'text', MAX_TEXT);
  const internal = body.internal === undefined ? false : cleanBoolean(body.internal, 'internal');
  await addMessage(req, id, text, internal);
  await reply(req, res, id, 201);
});

router.put('/tickets/:id/photo', imageBody, async (req, res) => {
  const id = cleanId(req.params.id);
  const image = readImage(req);
  const text = cleanOptionalText(req.query.text === undefined ? null : req.query.text, 'text', MAX_TEXT) || 'Photo';
  const internal = req.query.internal === 'true';
  await withTransaction(null, (client) => lockTicket(client, id));
  const key = await saveImage(image, 'wasla/support');
  await addMessage(req, id, text, internal, key);
  await reply(req, res, id, 201);
});

router.patch('/tickets/:id', async (req, res) => {
  const id = cleanId(req.params.id);
  const body = bodyOf(req);
  const changes = {};
  if (body.status !== undefined) {
    changes.status = cleanChoice(body.status, 'status', STATUSES);
  }
  if (body.priority !== undefined) {
    changes.priority = cleanChoice(body.priority, 'priority', PRIORITIES);
  }
  if (body.assignedTo !== undefined) {
    changes.assigned_to = body.assignedTo === null ? null
      : body.assignedTo === 'me' ? String(req.user.id) : cleanRef(body.assignedTo, 'assignedTo');
  }
  if (body.resolutionNote !== undefined) {
    changes.resolution_note = cleanOptionalText(body.resolutionNote, 'resolutionNote', MAX_TEXT);
  }
  if (body.cargoOutcome !== undefined) {
    changes.cargo_outcome = body.cargoOutcome === null ? null : cleanChoice(body.cargoOutcome, 'cargoOutcome', OUTCOMES);
  }
  if (Object.keys(changes).length === 0) {
    throw new AppError(400, 'INVALID_INPUT', 'Nothing to change');
  }
  await withTransaction(adminActor(req, changes.resolution_note || undefined), async (client) => {
    const ticket = await lockTicket(client, id);
    const next = { ...ticket, ...changes };
    const { rows: [evidence] } = await client.query('SELECT 1 FROM trips WHERE cancellation_ticket_id = $1', [id]);
    if (evidence && (Object.keys(changes).some((key) => ['resolution_note', 'cargo_outcome'].includes(key)
        && changes[key] !== ticket[key]) || !['resolved', 'closed'].includes(next.status))) {
      throw new AppError(409, 'TICKET_LOCKED', 'This ticket is the proof of a cancelled loaded trip and cannot change');
    }
    if (next.category === 'safety' && next.priority !== 'high') {
      throw new AppError(400, 'INVALID_INPUT', 'A safety ticket is always high priority', { field: 'priority' });
    }
    if (changes.assigned_to) {
      const { rows: [admin] } = await client.query("SELECT has_role($1, 'admin') AS ok", [changes.assigned_to]);
      if (!admin.ok) {
        throw new AppError(400, 'INVALID_INPUT', 'assignedTo must be an admin', { field: 'assignedTo' });
      }
    }
    if (next.cargo_outcome) {
      if (!next.trip_id) {
        throw new AppError(400, 'INVALID_INPUT', 'cargoOutcome needs a ticket about a trip', { field: 'cargoOutcome' });
      }
      if (!['resolved', 'closed'].includes(next.status) || !next.resolution_note) {
        throw new AppError(400, 'INVALID_INPUT', 'cargoOutcome needs status resolved and a resolutionNote',
          { field: 'cargoOutcome' });
      }
    }
    const keys = Object.keys(changes);
    await client.query(
      `UPDATE support_tickets SET ${keys.map((key, i) => `${key} = $${i + 2}`).join(', ')} WHERE id = $1`,
      [id, ...keys.map((key) => changes[key])],
    );
    if (next.status === 'resolved' && ticket.status !== 'resolved') {
      await notifyUser(client, ticket.user_id, 'ticket_resolved', { subject: ticket.subject }, { ticketId: id });
    }
  });
  await reply(req, res, id);
});

export default router;
