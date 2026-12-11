import { query } from '../db.js';
import { noticeText, sendNotice } from './mailer.js';

const ref = {
  ar: (p) => (p.groupId ? `طلبك المجمّع رقم ${p.groupId}` : `شحنتك رقم ${p.shipmentId}`),
  en: (p) => (p.groupId ? `your grouped order #${p.groupId}` : `your shipment #${p.shipmentId}`),
};
const stop = {
  ar: (p) => (p.stop ? ` (التوصيلة ${p.stop})` : ''),
  en: (p) => (p.stop ? ` (drop-off ${p.stop})` : ''),
};

const TEXTS = {
  driver_assigned: {
    ar: (p) => ['لقينا سواق', `${p.driver} قبل ${ref.ar(p)}.`],
    en: (p) => ['Driver found', `${p.driver} accepted ${ref.en(p)}.`],
  },
  driver_on_the_way: {
    ar: (p) => ['السواق في الطريق', `${p.driver} في الطريق لمكان التحميل.`],
    en: (p) => ['Driver on the way', `${p.driver} is on the way to the pickup.`],
  },
  driver_at_pickup: {
    ar: (p) => ['السواق وصل', `${p.driver} وصل مكان التحميل.`],
    en: (p) => ['Driver arrived', `${p.driver} arrived at the pickup.`],
  },
  cargo_on_the_way: {
    ar: (p) => ['الحمولة اتحركت', `الحمولة اتحمّلت، و${p.driver} في الطريق للتسليم.`],
    en: (p) => ['Cargo on the way', `The cargo is loaded and ${p.driver} is on the way to the drop-off.`],
  },
  driver_at_dropoff: {
    ar: (p) => ['السواق وصل مكان التسليم', `${p.driver} وصل مكان التسليم${stop.ar(p)}.`],
    en: (p) => ['Driver at the drop-off', `${p.driver} arrived at the drop-off${stop.en(p)}.`],
  },
  delivered: {
    ar: (p) => ['اتسلّمت', p.groupId ? `التوصيلة ${p.stop} من طلبك المجمّع رقم ${p.groupId} اتسلّمت.`
      : `شحنتك رقم ${p.shipmentId} اتسلّمت.`],
    en: (p) => ['Delivered', p.groupId ? `Drop-off ${p.stop} of your grouped order #${p.groupId} was delivered.`
      : `Your shipment #${p.shipmentId} was delivered.`],
  },
  searching_again: {
    ar: (p) => ['بندوّر على سواق تاني', `السواق مش هيقدر يكمّل ${ref.ar(p)}، وبندوّر لك على سواق تاني.`],
    en: (p) => ['Finding another driver', `The driver cannot continue ${ref.en(p)}, we are finding you another driver.`],
  },
  no_driver_found: {
    ar: (p) => ['ملقيناش سواق', `ملقيناش سواق لـ${ref.ar(p)}، والطلب اتلغى. لو دفعت من المحفظة، الفلوس رجعت.`],
    en: (p) => ['No driver found', `We could not find a driver for ${ref.en(p)} and it was cancelled. Any wallet payment came back.`],
  },
  trip_cancelled_by_customer: {
    ar: (p) => ['العميل لغى الرحلة', `العميل لغى ${p.groupId ? `الطلب المجمّع رقم ${p.groupId}` : `الشحنة رقم ${p.shipmentId}`}.`],
    en: (p) => ['The customer cancelled', `The customer cancelled ${p.groupId ? `grouped order #${p.groupId}` : `shipment #${p.shipmentId}`}.`],
  },
  trip_cancelled_by_admin: {
    ar: (p) => ['الرحلة اتلغت', `الإدارة لغت رحلة ${p.groupId ? `الطلب المجمّع رقم ${p.groupId}` : `الشحنة رقم ${p.shipmentId}`}.`],
    en: (p) => ['Trip cancelled', `Wasla cancelled your trip for ${p.groupId ? `grouped order #${p.groupId}` : `shipment #${p.shipmentId}`}.`],
  },
  shipment_cancelled_by_admin: {
    ar: (p) => ['الشحنة اتلغت', `الإدارة لغت ${ref.ar(p)}. لو عندك سؤال كلّم الدعم.`],
    en: (p) => ['Shipment cancelled', `Wasla cancelled ${ref.en(p)}. Contact support if you have a question.`],
  },
  dispute_opened: {
    ar: (p) => ['شكوى جديدة', `فيه شكوى اتفتحت على الشحنة رقم ${p.shipmentId}. اقراها ورد عليها قبل ما المهلة تخلص.`],
    en: (p) => ['New dispute', `A dispute was opened on shipment #${p.shipmentId}. Read it and answer before the deadline.`],
  },
  dispute_response: {
    ar: (p) => ['رد على الشكوى', `الطرف التاني رد على الشكوى بتاعة الشحنة رقم ${p.shipmentId}.`],
    en: (p) => ['Dispute answered', `The other side answered the dispute on shipment #${p.shipmentId}.`],
  },
  dispute_reminder: {
    ar: (p) => ['افتكر ترد على الشكوى', `فاضل أقل من 6 ساعات ترد على شكوى الشحنة رقم ${p.shipmentId}. بعدها وصلة هتقرر من غير ردك.`],
    en: (p) => ['Answer the dispute', `Less than 6 hours left to answer the dispute on shipment #${p.shipmentId}. After that Wasla decides without your answer.`],
  },
  dispute_update: {
    ar: (p) => ['رسالة في الشكوى', `رسالة من وصلة في شكوى الشحنة رقم ${p.shipmentId}: ${p.note}`],
    en: (p) => ['Dispute message', `Wasla wrote on the dispute of shipment #${p.shipmentId}: ${p.note}`],
  },
  dispute_resolved: {
    ar: (p) => ['الشكوى اتقفلت', `وصلة أخدت قرار في شكوى الشحنة رقم ${p.shipmentId}. افتحها تشوف القرار.`],
    en: (p) => ['Dispute decided', `Wasla decided the dispute on shipment #${p.shipmentId}. Open it to see the decision.`],
  },
  delivery_code_locked: {
    ar: (p) => ['كود التسليم اتقفل', `الكود اتكتب غلط كذا مرة في ${ref.ar(p)}. فريق الدعم هيكلمك ويبعت كود جديد.`],
    en: (p) => ['Delivery code locked', `The code was entered wrong too many times for ${ref.en(p)}. Wasla support will contact you with a new code.`],
  },
  ticket_opened: {
    ar: (p) => ['رسالة من الدعم', `فريق الدعم فتح معاك موضوع: ${p.subject}`],
    en: (p) => ['Message from support', `Wasla support opened a ticket with you: ${p.subject}`],
  },
  ticket_reply: {
    ar: (p) => ['رد من الدعم', `فيه رد جديد على: ${p.subject}`],
    en: (p) => ['Support replied', `There is a new reply on: ${p.subject}`],
  },
  ticket_resolved: {
    ar: (p) => ['مشكلتك اتحلت', `فريق الدعم حل: ${p.subject}`],
    en: (p) => ['Ticket resolved', `Wasla support resolved: ${p.subject}`],
  },
};

const TO_DRIVER = ['trip_cancelled_by_customer', 'trip_cancelled_by_admin'];
const PER_STOP = ['driver_at_dropoff', 'delivered'];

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

async function save(db, userId, language, type, params, data) {
  const lang = language === 'en' ? 'en' : 'ar';
  const [title, body] = TEXTS[type] ? TEXTS[type][lang](params) : noticeText(type, lang, params);
  await db.query(
    'INSERT INTO notifications (user_id, type, title, body, data) VALUES ($1, $2, $3, $4, $5::jsonb)',
    [userId, type, title, body, JSON.stringify(data)],
  );
}

export async function notifyUser(db, userId, type, params = {}, data = {}) {
  const { rows: [user] } = await db.query('SELECT preferred_language FROM users WHERE id = $1', [userId]);
  if (user) {
    await save(db, userId, user.preferred_language, type, params, data);
  }
}

export async function notifyAccount(userId, type, params = {}, data = {}) {
  const { rows: [user] } = await query('SELECT email, preferred_language FROM users WHERE id = $1', [userId]);
  if (!user) {
    return;
  }
  try {
    await save({ query }, userId, user.preferred_language, type, params, data);
  } catch (err) {
    console.error(`Notification failed (${type}):`, err.message);
  }
  if (user.email) {
    await sendNotice(user.email, user.preferred_language, type, params);
  }
}

export async function notifyTrip(db, tripId, type) {
  const { rows: [trip] } = await db.query(
    `SELECT t.id, t.group_id, t.shipment_id, t.driver_id, s.customer_id, du.full_name AS driver_name,
            (SELECT count(*)::int FROM shipments x
             WHERE x.group_id = t.group_id AND x.status <> 'cancelled'
               AND x.delivery_sequence <= s.delivery_sequence) AS stop
     FROM trips t
     JOIN shipments s ON s.id = t.shipment_id
     JOIN users du ON du.id = t.driver_id
     WHERE t.id = $1`,
    [tripId],
  );
  const perStop = PER_STOP.includes(type) || !trip.group_id;
  const params = {
    driver: trip.driver_name,
    groupId: trip.group_id,
    shipmentId: trip.shipment_id,
    stop: trip.group_id && PER_STOP.includes(type) ? trip.stop : null,
  };
  const data = { tripId: trip.id, shipmentId: perStop ? trip.shipment_id : null, groupId: trip.group_id };
  await notifyUser(db, TO_DRIVER.includes(type) ? trip.driver_id : trip.customer_id, type, params, data);
}

export async function notifyNoDriver(db, rows) {
  const seen = new Set();
  for (const row of rows) {
    const key = row.group_id ? `g${row.group_id}` : `s${row.id}`;
    if (!seen.has(key)) {
      seen.add(key);
      await notifyUser(db, row.customer_id, 'no_driver_found', { groupId: row.group_id, shipmentId: row.id },
        { tripId: null, shipmentId: row.group_id ? null : row.id, groupId: row.group_id });
    }
  }
}
