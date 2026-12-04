import { pool } from '../db.js';
import { AppError } from '../errors.js';
import {
  invalid, cleanInteger, cleanOptionalText, cleanRef,
} from './validate.js';

const MAX_TAGS = 10;
const CUSTOMER_FIELDS = ['rating', 'vehicleRating', 'serviceRating', 'comment', 'tagIds'];
const DRIVER_FIELDS = ['rating', 'comment', 'tagIds'];

const SCOPE_SQL = `SELECT t.id, t.status, t.driver_id, s.customer_id
  FROM trips t JOIN shipments s ON s.id = t.shipment_id`;

function stars(body, key, required) {
  if (body[key] === undefined || body[key] === null) {
    if (required) {
      throw invalid(key, `${key} is required`);
    }
    return null;
  }
  return cleanInteger(body[key], key, 1, 5);
}

export function readReview(body, fromCustomer) {
  const known = fromCustomer ? CUSTOMER_FIELDS : DRIVER_FIELDS;
  for (const key of Object.keys(body)) {
    if (!known.includes(key)) {
      throw invalid(key, `${key} is not a known field`);
    }
  }
  let tagIds = [];
  if (body.tagIds !== undefined && body.tagIds !== null) {
    if (!Array.isArray(body.tagIds) || body.tagIds.length > MAX_TAGS) {
      throw invalid('tagIds', `tagIds must be a list of at most ${MAX_TAGS} ids`);
    }
    tagIds = [...new Set(body.tagIds.map((id) => cleanRef(id, 'tagIds')))];
  }
  return {
    rating: stars(body, 'rating', true),
    vehicleRating: fromCustomer ? stars(body, 'vehicleRating', false) : null,
    serviceRating: fromCustomer ? stars(body, 'serviceRating', false) : null,
    comment: body.comment === undefined ? null : cleanOptionalText(body.comment, 'comment', 500),
    tagIds,
  };
}

export function toRating(average, count) {
  return {
    average: average === null || average === undefined ? null : Number(average),
    count: Number(count || 0),
  };
}

function toReview(row) {
  return {
    id: row.id,
    rating: row.rating,
    vehicleRating: row.vehicle_rating,
    serviceRating: row.service_rating,
    comment: row.comment,
    tagIds: row.tag_ids ? row.tag_ids.split(',') : [],
    createdAt: row.created_at,
  };
}

function scopeOf(kind, id, userId) {
  if (kind === 'shipment') {
    return [`${SCOPE_SQL} WHERE t.shipment_id = $1 AND s.group_id IS NULL AND t.status <> 'cancelled'`, [id]];
  }
  if (kind === 'group') {
    return [`${SCOPE_SQL} WHERE t.group_id = $1 AND t.status <> 'cancelled' ORDER BY s.delivery_sequence, t.id`, [id]];
  }
  return [
    `${SCOPE_SQL}
     WHERE t.status <> 'cancelled' AND t.driver_id = $2
       AND (t.id = $1 OR t.group_id = (SELECT group_id FROM trips WHERE id = $1))
     ORDER BY s.delivery_sequence NULLS FIRST, t.id`,
    [id, userId],
  ];
}

async function reviewState(db, kind, id, reviewerId) {
  const [sql, params] = scopeOf(kind, id, reviewerId);
  const { rows: trips } = await db.query(sql, params);
  if (trips.length === 0) {
    return { trips, target: null, mine: null };
  }
  const { rows: [mine] } = await db.query(
    `SELECT r.*, (SELECT string_agg(ts.tag_id::text, ',' ORDER BY ts.tag_id)
                  FROM review_tag_selections ts WHERE ts.review_id = r.id) AS tag_ids
     FROM reviews r
     WHERE r.reviewer_id = $1 AND r.trip_id = ANY(string_to_array($2, ',')::bigint[])
     ORDER BY r.id LIMIT 1`,
    [reviewerId, trips.map((t) => t.id).join(',')],
  );
  const finished = trips.every((t) => t.status === 'delivered');
  return { trips, target: finished ? trips[0] : null, mine: mine ? toReview(mine) : null };
}

export async function reviewInfo(kind, id, reviewerId) {
  if (!reviewerId) {
    return { canReview: false, myReview: null };
  }
  const state = await reviewState(pool, kind, id, reviewerId);
  return { canReview: Boolean(state.target) && !state.mine, myReview: state.mine };
}

export async function submitReview(client, kind, id, reviewerId, review) {
  const state = await reviewState(client, kind, id, reviewerId);
  if (state.mine) {
    throw new AppError(409, 'ALREADY_REVIEWED', 'You already rated this trip');
  }
  if (!state.target) {
    throw new AppError(409, 'NOT_DELIVERED', 'You can rate after the delivery');
  }
  const fromCustomer = state.target.customer_id === reviewerId;
  if (review.tagIds.length > 0) {
    const { rows: [tags] } = await client.query(
      `SELECT count(*)::int AS n FROM review_tags
       WHERE id = ANY(string_to_array($1, ',')::bigint[]) AND is_active AND direction = $2`,
      [review.tagIds.join(','), fromCustomer ? 'customer_to_driver' : 'driver_to_customer'],
    );
    if (tags.n !== review.tagIds.length) {
      throw new AppError(400, 'INVALID_TAG', 'One of the tags is not for this kind of rating', { field: 'tagIds' });
    }
  }
  const { rows: [saved] } = await client.query(
    `INSERT INTO reviews (trip_id, reviewer_id, reviewee_id, rating, vehicle_rating, service_rating, comment)
     VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING id`,
    [state.target.id, reviewerId, fromCustomer ? state.target.driver_id : state.target.customer_id,
      review.rating, review.vehicleRating, review.serviceRating, review.comment],
  );
  if (review.tagIds.length > 0) {
    await client.query(
      `INSERT INTO review_tag_selections (review_id, tag_id)
       SELECT $1, tag FROM unnest(string_to_array($2, ',')::bigint[]) AS tag`,
      [saved.id, review.tagIds.join(',')],
    );
  }
}

const LIST_SQL = `SELECT r.id, r.trip_id, t.group_id, r.reviewer_id, ru.full_name AS reviewer_name, r.rating,
    r.vehicle_rating, r.service_rating, r.comment, r.created_at,
    CASE WHEN r.reviewer_id = s.customer_id THEN 'customer' ELSE 'driver' END AS from_side,
    COALESCE((SELECT json_agg(json_build_object('id', rt.id::text, 'code', rt.code, 'nameAr', rt.name_ar,
                                                'nameEn', rt.name_en, 'sentiment', rt.sentiment) ORDER BY rt.id)
              FROM review_tag_selections ts JOIN review_tags rt ON rt.id = ts.tag_id
              WHERE ts.review_id = r.id), '[]') AS tags
  FROM reviews r
  JOIN trips t ON t.id = r.trip_id
  JOIN shipments s ON s.id = t.shipment_id
  JOIN users ru ON ru.id = r.reviewer_id`;

function toListed(row) {
  return {
    id: row.id,
    tripId: row.trip_id,
    groupId: row.group_id,
    from: row.from_side,
    rating: row.rating,
    vehicleRating: row.vehicle_rating,
    serviceRating: row.service_rating,
    comment: row.comment,
    tags: row.tags,
    createdAt: row.created_at,
  };
}

export async function tripReviews(tripId) {
  const { rows } = await pool.query(
    `${LIST_SQL}
     WHERE r.trip_id = $1
        OR t.group_id = (SELECT group_id FROM trips WHERE id = $1)
     ORDER BY r.id`,
    [tripId],
  );
  return rows.map(toListed);
}

export async function lastReviewsOf(userId, limit = 10) {
  const { rows } = await pool.query(`${LIST_SQL} WHERE r.reviewee_id = $1 ORDER BY r.id DESC LIMIT $2`, [userId, limit]);
  return rows.map((row) => ({ ...toListed(row), customer: { id: row.reviewer_id, name: row.reviewer_name } }));
}

export async function ratingOf(userId) {
  const { rows: [row] } = await pool.query(
    'SELECT average_rating, reviews_count FROM user_ratings WHERE user_id = $1',
    [userId],
  );
  return row ? toRating(row.average_rating, row.reviews_count) : toRating(null, 0);
}
