import express from 'express';
import { query, withTransaction } from '../db.js';
import { AppError } from '../errors.js';
import { bodyOf } from './fields.js';
import { POINT_SQL } from './route.js';
import {
  IMAGE_TYPES, MAX_IMAGE_MB, readImage, saveImage, imageUrl,
} from './storage.js';
import { FINISHED } from './trips.js';
import { cleanText, cleanCoordinate, cleanRef, invalid } from './validate.js';

const PAGE_SIZE = 50;
const MAX_TEXT = 1000;
const imageBody = express.raw({ type: IMAGE_TYPES, limit: `${MAX_IMAGE_MB}mb` });

const MESSAGE_COLUMNS = `id, sender_id, message_type, body, attachment_storage_key,
  ST_X(location::geometry) AS lng, ST_Y(location::geometry) AS lat, created_at, read_at`;

function noDriver() {
  return new AppError(409, 'NO_DRIVER_YET', 'The chat opens when a driver accepts');
}

function closed() {
  return new AppError(409, 'CHAT_CLOSED', 'The chat closed when the trip ended');
}

async function findTarget(db, kind, id, lock = '') {
  if (kind === 'shipment') {
    const { rows: [trip] } = await db.query(
      `SELECT id, driver_id, status FROM trips WHERE shipment_id = $1 ORDER BY id DESC LIMIT 1 ${lock}`,
      [id],
    );
    return trip ? {
      tripId: trip.id, groupId: null, driverId: trip.driver_id, active: !FINISHED.includes(trip.status),
    } : null;
  }
  let groupId = id;
  let driverId;
  if (kind === 'trip') {
    const { rows: [trip] } = await db.query(`SELECT id, group_id, driver_id, status FROM trips WHERE id = $1 ${lock}`, [id]);
    if (!trip) {
      return null;
    }
    if (!trip.group_id) {
      return {
        tripId: trip.id, groupId: null, driverId: trip.driver_id, active: !FINISHED.includes(trip.status),
      };
    }
    groupId = trip.group_id;
    driverId = trip.driver_id;
  } else {
    const { rows: [last] } = await db.query(
      'SELECT driver_id FROM trips WHERE group_id = $1 ORDER BY id DESC LIMIT 1',
      [groupId],
    );
    if (!last) {
      return null;
    }
    driverId = last.driver_id;
  }
  const { rows } = await db.query(`SELECT status FROM trips WHERE group_id = $1 AND driver_id = $2 ${lock}`,
    [groupId, driverId]);
  return {
    tripId: null, groupId, driverId, active: rows.some((row) => !FINISHED.includes(row.status)),
  };
}

async function findConversation(db, target) {
  const { rows: [conversation] } = target.tripId
    ? await db.query('SELECT * FROM conversations WHERE trip_id = $1', [target.tripId])
    : await db.query('SELECT * FROM conversations WHERE group_id = $1 AND driver_id = $2',
      [target.groupId, target.driverId]);
  return conversation || null;
}

async function openConversation(client, target) {
  if (target.tripId) {
    await client.query('INSERT INTO conversations (trip_id) VALUES ($1) ON CONFLICT (trip_id) DO NOTHING',
      [target.tripId]);
  } else {
    await client.query(
      'INSERT INTO conversations (group_id, driver_id) VALUES ($1, $2) ON CONFLICT (group_id, driver_id) DO NOTHING',
      [target.groupId, target.driverId],
    );
  }
  return findConversation(client, target);
}

function toMessage(row, viewerId, driverId, baseUrl) {
  return {
    id: row.id,
    type: row.message_type,
    text: row.body,
    photoUrl: row.attachment_storage_key ? imageUrl(row.attachment_storage_key, baseUrl) : null,
    location: row.lat === null ? null : { lat: Number(row.lat), lng: Number(row.lng) },
    from: String(row.sender_id) === String(driverId) ? 'driver' : 'customer',
    mine: viewerId !== null && String(row.sender_id) === String(viewerId),
    createdAt: row.created_at,
    readAt: row.read_at,
  };
}

function toChat(conversation, target) {
  return {
    id: conversation ? conversation.id : null,
    open: conversation ? conversation.closed_at === null : target.active,
    closedAt: conversation ? conversation.closed_at : null,
  };
}

export async function chatSummary(kind, id, viewerId) {
  const target = await findTarget({ query }, kind, id);
  if (!target) {
    return null;
  }
  const conversation = await findConversation({ query }, target);
  let unread = 0;
  if (conversation) {
    const { rows: [count] } = await query(
      `SELECT count(*)::int AS n FROM messages
       WHERE conversation_id = $1 AND sender_id <> $2 AND read_at IS NULL`,
      [conversation.id, viewerId],
    );
    unread = count.n;
  }
  return { ...toChat(conversation, target), unreadMessages: unread };
}

export async function chatCount(kind, id) {
  const target = await findTarget({ query }, kind, id);
  if (!target) {
    return null;
  }
  const conversation = await findConversation({ query }, target);
  let count = 0;
  if (conversation) {
    const { rows: [row] } = await query('SELECT count(*)::int AS n FROM messages WHERE conversation_id = $1',
      [conversation.id]);
    count = row.n;
  }
  return { ...toChat(conversation, target), messagesCount: count };
}

export async function readChat(kind, id, viewerId, params, baseUrl) {
  const after = params.after === undefined ? null : cleanRef(params.after, 'after');
  const before = params.before === undefined ? null : cleanRef(params.before, 'before');
  if (after && before) {
    throw invalid('after', 'Send after or before, not both');
  }
  const target = await findTarget({ query }, kind, id);
  if (!target) {
    throw noDriver();
  }
  const conversation = await findConversation({ query }, target);
  if (!conversation) {
    return { chat: toChat(null, target), messages: [], hasMore: false };
  }
  if (viewerId !== null) {
    await query(
      'UPDATE messages SET read_at = now() WHERE conversation_id = $1 AND sender_id <> $2 AND read_at IS NULL',
      [conversation.id, viewerId],
    );
  }
  let rows;
  if (after) {
    ({ rows } = await query(
      `SELECT ${MESSAGE_COLUMNS} FROM messages WHERE conversation_id = $1 AND id > $2 ORDER BY id LIMIT $3`,
      [conversation.id, after, PAGE_SIZE + 1],
    ));
  } else {
    ({ rows } = await query(
      `SELECT ${MESSAGE_COLUMNS} FROM messages
       WHERE conversation_id = $1 AND ($2::bigint IS NULL OR id < $2) ORDER BY id DESC LIMIT $3`,
      [conversation.id, before, PAGE_SIZE + 1],
    ));
  }
  const hasMore = rows.length > PAGE_SIZE;
  rows = rows.slice(0, PAGE_SIZE);
  if (!after) {
    rows.reverse();
  }
  return {
    chat: toChat(conversation, target),
    messages: rows.map((row) => toMessage(row, viewerId, target.driverId, baseUrl)),
    hasMore,
  };
}

function readContent(body) {
  const hasText = body.text !== undefined;
  const hasLocation = body.location !== undefined;
  if (hasText === hasLocation) {
    throw invalid('text', 'Send text or location');
  }
  if (hasText) {
    return { type: 'text', text: cleanText(body.text, 'text', MAX_TEXT) };
  }
  const place = body.location;
  if (!place || typeof place !== 'object') {
    throw invalid('location', 'location must be { lat, lng }');
  }
  return {
    type: 'location',
    lat: cleanCoordinate(place.lat, 'location.lat', 90),
    lng: cleanCoordinate(place.lng, 'location.lng', 180),
  };
}

async function liveTarget(db, kind, id, lock = '') {
  const target = await findTarget(db, kind, id, lock);
  if (!target) {
    throw noDriver();
  }
  if (!target.active) {
    throw closed();
  }
  return target;
}

async function sendMessage(actor, kind, id, content, baseUrl) {
  return withTransaction(actor, async (client) => {
    const target = await liveTarget(client, kind, id, 'FOR SHARE');
    const conversation = await openConversation(client, target);
    if (conversation.closed_at) {
      throw closed();
    }
    const { rows: [row] } = await client.query(
      `INSERT INTO messages (conversation_id, sender_id, message_type, body, attachment_storage_key, location)
       VALUES ($1, $2, $3, $4, $5, CASE WHEN $3 = 'location' THEN ${POINT_SQL('$6', '$7')} END)
       RETURNING ${MESSAGE_COLUMNS}`,
      [conversation.id, actor.id, content.type, content.text || null, content.key || null,
        content.lng === undefined ? null : content.lng, content.lat === undefined ? null : content.lat],
    );
    return toMessage(row, actor.id, target.driverId, baseUrl);
  });
}

export function addChatRoutes(router, path, kind, ownedId, actorOf, baseUrl) {
  router.get(`${path}/chat`, async (req, res) => {
    const id = await ownedId(req);
    res.json(await readChat(kind, id, req.user.id, req.query, baseUrl(req)));
  });

  router.post(`${path}/chat`, async (req, res) => {
    const id = await ownedId(req);
    const content = readContent(bodyOf(req));
    res.status(201).json({ message: await sendMessage(actorOf(req), kind, id, content, baseUrl(req)) });
  });

  router.put(`${path}/chat/photo`, imageBody, async (req, res) => {
    const id = await ownedId(req);
    const image = readImage(req);
    await liveTarget({ query }, kind, id);
    const key = await saveImage(image, 'wasla/chats');
    res.status(201).json({ message: await sendMessage(actorOf(req), kind, id, { type: 'image', key }, baseUrl(req)) });
  });
}
