import { query, withTransaction } from '../db.js';
import { AppError } from '../errors.js';
import { imageUrl } from './storage.js';
import { cleanText, cleanChoice, cleanRef } from './validate.js';
import { notifyUser } from './notifications.js';

export const CATEGORIES = ['account', 'trip', 'payment', 'safety', 'other'];
export const MAX_TEXT = 2000;
export const ACTIVE = ['open', 'waiting_user'];
export const DONE = ['resolved', 'closed'];

export function readTicketFields(body) {
  const category = cleanChoice(body.category, 'category', CATEGORIES);
  return {
    category,
    subject: cleanText(body.subject, 'subject', 150),
    text: cleanText(body.text, 'text', MAX_TEXT),
    tripId: body.tripId === undefined || body.tripId === null ? null : cleanRef(body.tripId, 'tripId'),
    shipmentId: body.shipmentId === undefined || body.shipmentId === null ? null : cleanRef(body.shipmentId, 'shipmentId'),
  };
}

export async function checkLinks(db, userId, fields) {
  if (fields.tripId) {
    const { rows: [row] } = await db.query('SELECT trip_party($1, $2) AS party', [fields.tripId, userId]);
    if (!row.party) {
      throw new AppError(404, 'NOT_FOUND', 'Trip not found', { field: 'tripId' });
    }
  }
  if (fields.shipmentId) {
    const { rows: [row] } = await db.query(
      `SELECT 1 FROM shipments s WHERE s.id = $1 AND (s.customer_id = $2
         OR EXISTS (SELECT 1 FROM trips t WHERE t.shipment_id = s.id AND t.driver_id = $2))`,
      [fields.shipmentId, userId],
    );
    if (!row) {
      throw new AppError(404, 'NOT_FOUND', 'Shipment not found', { field: 'shipmentId' });
    }
  }
}

export async function insertTicket(db, ticket) {
  const { rows: [row] } = await db.query(
    `INSERT INTO support_tickets (user_id, user_role, opened_by, trip_id, shipment_id, category, priority, subject)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id`,
    [ticket.userId, ticket.role, ticket.openedBy, ticket.tripId, ticket.shipmentId, ticket.category,
      ticket.category === 'safety' ? 'high' : ticket.priority || 'normal', ticket.subject],
  );
  return row.id;
}

export async function insertMessage(db, ticketId, senderId, text, key = null, internal = false) {
  await db.query(
    `INSERT INTO support_messages (ticket_id, sender_id, body, attachment_storage_key, is_internal)
     VALUES ($1, $2, $3, $4, $5)`,
    [ticketId, senderId, text, key, internal],
  );
}

export function closedTicket() {
  return new AppError(409, 'TICKET_CLOSED', 'This ticket is closed, open a new one');
}

export const TICKET_SQL = `SELECT tk.*,
    (SELECT max(m.created_at) FROM support_messages m WHERE m.ticket_id = tk.id AND NOT m.is_internal) AS last_message_at
  FROM support_tickets tk`;

export function toTicket(row) {
  return {
    id: row.id,
    category: row.category,
    priority: row.priority,
    status: row.status,
    subject: row.subject,
    role: row.user_role,
    tripId: row.trip_id,
    shipmentId: row.shipment_id,
    openedBy: row.opened_by === null ? 'system' : String(row.opened_by) === String(row.user_id) ? 'user' : 'admin',
    resolutionNote: row.resolution_note,
    createdAt: row.created_at,
    resolvedAt: row.resolved_at,
    lastMessageAt: row.last_message_at || row.created_at,
  };
}

export async function ticketMessages(ticket, withInternal, baseUrl) {
  const { rows } = await query(
    `SELECT m.*, u.full_name FROM support_messages m JOIN users u ON u.id = m.sender_id
     WHERE m.ticket_id = $1 AND ($2 OR NOT m.is_internal) ORDER BY m.id`,
    [ticket.id, withInternal],
  );
  return rows.map((m) => ({
    id: m.id,
    text: m.body,
    photoUrl: m.attachment_storage_key ? imageUrl(m.attachment_storage_key, baseUrl) : null,
    from: String(m.sender_id) === String(ticket.user_id) ? 'user' : 'support',
    ...(withInternal ? { senderId: m.sender_id, senderName: m.full_name, internal: m.is_internal } : {}),
    createdAt: m.created_at,
    readAt: m.read_at,
  }));
}

const LOCKED_SUBJECT = {
  ar: (p) => `كود التسليم اتقفل: ${p.groupId ? `الطلب المجمّع رقم ${p.groupId}` : `الشحنة رقم ${p.shipmentId}`}`,
  en: (p) => `Delivery code locked: ${p.groupId ? `grouped order #${p.groupId}` : `shipment #${p.shipmentId}`}`,
};

export async function codeLockedTicket(tripId) {
  return withTransaction(null, async (client) => {
    const { rows: [trip] } = await client.query(
      `SELECT t.id, t.shipment_id, t.group_id, s.customer_id, u.preferred_language
       FROM trips t JOIN shipments s ON s.id = t.shipment_id JOIN users u ON u.id = s.customer_id
       WHERE t.id = $1 FOR UPDATE OF t`,
      [tripId],
    );
    const { rows: [old] } = await client.query(
      `SELECT id FROM support_tickets
       WHERE trip_id = $1 AND opened_by IS NULL AND status IN ('open', 'waiting_user')`,
      [tripId],
    );
    if (old) {
      return old.id;
    }
    const params = { shipmentId: trip.shipment_id, groupId: trip.group_id };
    const id = await insertTicket(client, {
      userId: trip.customer_id,
      role: 'customer',
      openedBy: null,
      tripId: trip.id,
      shipmentId: trip.shipment_id,
      category: 'trip',
      priority: 'high',
      subject: LOCKED_SUBJECT[trip.preferred_language === 'en' ? 'en' : 'ar'](params),
    });
    await notifyUser(client, trip.customer_id, 'delivery_code_locked', params,
      { tripId: trip.id, shipmentId: trip.shipment_id, groupId: trip.group_id, ticketId: id });
    return id;
  });
}
