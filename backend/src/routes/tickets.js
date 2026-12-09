import express, { Router } from 'express';
import { query, withTransaction } from '../db.js';
import { AppError } from '../errors.js';
import { requireAuth } from '../middleware/auth.js';
import { bodyOf } from '../lib/fields.js';
import {
  cleanId, cleanChoice, cleanInteger, cleanText, cleanOptionalText,
} from '../lib/validate.js';
import {
  IMAGE_TYPES, MAX_IMAGE_MB, readImage, saveImage,
} from '../lib/storage.js';
import {
  ACTIVE, DONE, MAX_TEXT, TICKET_SQL, readTicketFields, checkLinks, insertTicket, insertMessage, closedTicket,
  toTicket, ticketMessages,
} from '../lib/tickets.js';

const router = Router();
const PAGE_SIZE = 20;
const MAX_ACTIVE = 5;
const imageBody = express.raw({ type: IMAGE_TYPES, limit: `${MAX_IMAGE_MB}mb` });
const FILTERS = { active: ACTIVE, done: DONE };

router.use(requireAuth);

function baseUrl(req) {
  return `${req.protocol}://${req.get('host')}`;
}

function roleOf(req, value) {
  const roles = ['customer', 'driver'].filter((role) => req.user.roles.includes(role));
  if (roles.length === 0) {
    throw new AppError(403, 'ROLE_REQUIRED', 'This needs a customer or driver account');
  }
  if (value === undefined) {
    if (roles.length > 1) {
      throw new AppError(400, 'INVALID_INPUT', 'Send role: customer or driver', { field: 'role' });
    }
    return roles[0];
  }
  const role = cleanChoice(value, 'role', ['customer', 'driver']);
  if (!roles.includes(role)) {
    throw new AppError(403, 'ROLE_REQUIRED', `This needs a ${role} account`);
  }
  return role;
}

async function ownTicket(db, id, userId, lock = '') {
  const { rows: [ticket] } = await db.query(
    `SELECT * FROM support_tickets WHERE id = $1 AND user_id = $2 ${lock}`,
    [id, userId],
  );
  if (!ticket) {
    throw new AppError(404, 'NOT_FOUND', 'Ticket not found');
  }
  return ticket;
}

async function unreadOf(ticketId, userId) {
  const { rows: [row] } = await query(
    `SELECT count(*)::int AS n FROM support_messages
     WHERE ticket_id = $1 AND sender_id <> $2 AND NOT is_internal AND read_at IS NULL`,
    [ticketId, userId],
  );
  return row.n;
}

async function reply(req, res, id, status = 200) {
  await query(
    `UPDATE support_messages SET read_at = now()
     WHERE ticket_id = $1 AND sender_id <> $2 AND NOT is_internal AND read_at IS NULL`,
    [id, req.user.id],
  );
  const { rows: [row] } = await query(`${TICKET_SQL} WHERE tk.id = $1`, [id]);
  res.status(status).json({ ticket: toTicket(row), messages: await ticketMessages(row, false, baseUrl(req)) });
}

router.get('/', async (req, res) => {
  const status = req.query.status === undefined ? null
    : cleanChoice(req.query.status, 'status', Object.keys(FILTERS));
  const page = req.query.page === undefined ? 1 : cleanInteger(Number(req.query.page), 'page', 1, 100000);
  const { rows } = await query(
    `SELECT * FROM (${TICKET_SQL} WHERE tk.user_id = $1) l
     WHERE ($2::text IS NULL OR l.status = ANY(string_to_array($2, ',')))
     ORDER BY COALESCE(l.last_message_at, l.created_at) DESC, l.id DESC
     LIMIT ${PAGE_SIZE + 1} OFFSET $3`,
    [req.user.id, status ? FILTERS[status].join(',') : null, (page - 1) * PAGE_SIZE],
  );
  const tickets = await Promise.all(rows.slice(0, PAGE_SIZE).map(async (row) => ({
    ...toTicket(row), unreadMessages: await unreadOf(row.id, req.user.id),
  })));
  res.json({ tickets, page, hasMore: rows.length > PAGE_SIZE });
});

router.post('/', async (req, res) => {
  const body = bodyOf(req);
  const role = roleOf(req, body.role);
  const fields = readTicketFields(body);
  const id = await withTransaction({ id: req.user.id, role }, async (client) => {
    await client.query('SELECT id FROM users WHERE id = $1 FOR UPDATE', [req.user.id]);
    const { rows: [count] } = await client.query(
      `SELECT count(*)::int AS n FROM support_tickets
       WHERE user_id = $1 AND opened_by = $1 AND status IN ('open', 'waiting_user')`,
      [req.user.id],
    );
    if (count.n >= MAX_ACTIVE) {
      throw new AppError(409, 'TOO_MANY_TICKETS', `You have ${MAX_ACTIVE} open tickets, wait for an answer first`);
    }
    await checkLinks(client, req.user.id, fields);
    const ticketId = await insertTicket(client, { ...fields, userId: req.user.id, role, openedBy: req.user.id });
    await insertMessage(client, ticketId, req.user.id, fields.text);
    return ticketId;
  });
  await reply(req, res, id, 201);
});

router.get('/:id', async (req, res) => {
  const id = cleanId(req.params.id);
  await ownTicket({ query }, id, req.user.id);
  await reply(req, res, id);
});

async function addMessage(req, ticket, text, key) {
  await withTransaction({ id: req.user.id, role: ticket.user_role }, async (client) => {
    const locked = await ownTicket(client, ticket.id, req.user.id, 'FOR UPDATE');
    if (locked.status === 'closed') {
      throw closedTicket();
    }
    await insertMessage(client, ticket.id, req.user.id, text, key);
    if (locked.status === 'waiting_user') {
      await client.query("UPDATE support_tickets SET status = 'open' WHERE id = $1", [ticket.id]);
    }
  });
}

router.post('/:id/messages', async (req, res) => {
  const id = cleanId(req.params.id);
  const text = cleanText(bodyOf(req).text, 'text', MAX_TEXT);
  const ticket = await ownTicket({ query }, id, req.user.id);
  if (ticket.status === 'closed') {
    throw closedTicket();
  }
  await addMessage(req, ticket, text);
  await reply(req, res, id, 201);
});

router.put('/:id/photo', imageBody, async (req, res) => {
  const id = cleanId(req.params.id);
  const image = readImage(req);
  const text = cleanOptionalText(req.query.text === undefined ? null : req.query.text, 'text', MAX_TEXT) || 'Photo';
  const ticket = await ownTicket({ query }, id, req.user.id);
  if (ticket.status === 'closed') {
    throw closedTicket();
  }
  const key = await saveImage(image, 'wasla/support');
  await addMessage(req, ticket, text, key);
  await reply(req, res, id, 201);
});

export default router;
