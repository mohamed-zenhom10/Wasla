import { Router } from 'express';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { requireAuth } from '../middleware/auth.js';
import { bodyOf } from '../lib/fields.js';
import {
  cleanId, cleanChoice, cleanInteger, cleanText,
} from '../lib/validate.js';
import { toNotification } from '../lib/notifications.js';

const PAGE_SIZE = 20;
const APP_ROLES = { customer: 'customer', driver: 'driver', admin: 'admin' };

export const notificationsRouter = Router();
export const devicesRouter = Router();

notificationsRouter.use(requireAuth);
devicesRouter.use(requireAuth);

async function unreadCount(userId) {
  const { rows: [row] } = await query(
    'SELECT count(*)::int AS n FROM notifications WHERE user_id = $1 AND read_at IS NULL',
    [userId],
  );
  return row.n;
}

notificationsRouter.get('/', async (req, res) => {
  const page = req.query.page === undefined ? 1 : cleanInteger(Number(req.query.page), 'page', 1, 100000);
  const { rows } = await query(
    `SELECT * FROM notifications WHERE user_id = $1
     ORDER BY created_at DESC, id DESC
     LIMIT ${PAGE_SIZE + 1} OFFSET $2`,
    [req.user.id, (page - 1) * PAGE_SIZE],
  );
  res.json({
    notifications: rows.slice(0, PAGE_SIZE).map(toNotification),
    page,
    hasMore: rows.length > PAGE_SIZE,
    unreadCount: await unreadCount(req.user.id),
  });
});

notificationsRouter.get('/unread-count', async (req, res) => {
  res.json({ unreadCount: await unreadCount(req.user.id) });
});

notificationsRouter.post('/read-all', async (req, res) => {
  await query('UPDATE notifications SET read_at = now() WHERE user_id = $1 AND read_at IS NULL', [req.user.id]);
  res.json({ unreadCount: 0 });
});

notificationsRouter.post('/:id/read', async (req, res) => {
  const id = cleanId(req.params.id);
  const { rows: [row] } = await query(
    `UPDATE notifications SET read_at = COALESCE(read_at, now())
     WHERE id = $1 AND user_id = $2 RETURNING *`,
    [id, req.user.id],
  );
  if (!row) {
    throw new AppError(404, 'NOT_FOUND', 'Notification not found');
  }
  res.json({ notification: toNotification(row), unreadCount: await unreadCount(req.user.id) });
});

devicesRouter.put('/', async (req, res) => {
  const body = bodyOf(req);
  const token = cleanText(body.fcmToken, 'fcmToken', 4096);
  const platform = cleanChoice(body.platform, 'platform', ['android', 'ios', 'web']);
  const app = cleanChoice(body.app, 'app', Object.keys(APP_ROLES));
  if (!req.user.roles.includes(APP_ROLES[app])) {
    throw new AppError(403, 'ROLE_REQUIRED', `This needs a ${APP_ROLES[app]} account`);
  }
  const { rows: [device] } = await query(
    `INSERT INTO user_devices (user_id, fcm_token, platform, app) VALUES ($1, $2, $3, $4)
     ON CONFLICT (fcm_token) DO UPDATE
       SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, app = EXCLUDED.app, last_seen_at = now()
     RETURNING platform, app, last_seen_at`,
    [req.user.id, token, platform, app],
  );
  res.json({ device: { platform: device.platform, app: device.app, lastSeenAt: device.last_seen_at } });
});

devicesRouter.delete('/', async (req, res) => {
  const token = cleanText(bodyOf(req).fcmToken, 'fcmToken', 4096);
  const { rowCount } = await query('DELETE FROM user_devices WHERE fcm_token = $1 AND user_id = $2', [token, req.user.id]);
  res.json({ removed: rowCount > 0 });
});
