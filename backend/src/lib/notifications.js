const TEXTS = {};

export function toNotification(row) {
  return {
    id: row.id,
    type: row.type,
    title: row.title,
    body: row.body,
    data: row.data,
    readAt: row.read_at,
    createdAt: row.created_at,
  };
}

export async function notifyUser(db, userId, type, params = {}, data = {}) {
  const { rows: [user] } = await db.query('SELECT preferred_language FROM users WHERE id = $1', [userId]);
  if (!user) {
    return;
  }
  const text = TEXTS[type];
  if (!text) {
    throw new Error(`Unknown notification type ${type}`);
  }
  const [title, body] = text[user.preferred_language === 'en' ? 'en' : 'ar'](params);
  await db.query(
    'INSERT INTO notifications (user_id, type, title, body, data) VALUES ($1, $2, $3, $4, $5::jsonb)',
    [userId, type, title, body, JSON.stringify(data)],
  );
}
