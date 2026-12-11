import { query } from '../db.js';
import { AppError } from '../errors.js';
import { imageUrl } from './storage.js';
import { POINT_SQL } from './route.js';
import { reviewInfo, toRating } from './reviews.js';
import { chatSummary } from './chat.js';
import { disputeTrip, disputeState } from './disputes.js';

export const EXECUTING = ['heading_to_pickup', 'arrived_at_pickup', 'loaded', 'heading_to_dropoff', 'arrived_at_dropoff'];
export const FINISHED = ['delivered', 'cancelled'];
export const BEFORE_LOADING = ['assigned', 'heading_to_pickup', 'arrived_at_pickup'];

export const JOB_COLUMNS = `s.id AS shipment_id, s.cargo_category_id, s.size_option_id, s.cargo_description,
  s.item_count, s.is_fragile, s.weight_kg, s.helpers_count,
  s.pickup_address, s.pickup_notes,
  ST_X(s.pickup_location::geometry) AS pickup_lng, ST_Y(s.pickup_location::geometry) AS pickup_lat,
  s.dropoff_address, s.dropoff_notes,
  ST_X(s.dropoff_location::geometry) AS dropoff_lng, ST_Y(s.dropoff_location::geometry) AS dropoff_lat,
  s.pickup_type, s.pickup_window_start, s.pickup_window_end, s.route_distance_m, s.route_duration_s,
  s.payment_method, s.fare_paid_by,
  q.amount AS fare_amount, q.customer_amount,
  round(q.amount * q.commission_rate, 2) AS commission_amount,
  q.amount - round(q.amount * q.commission_rate, 2) AS driver_earning`;

export const TRIP_SQL = `SELECT t.id, t.group_id, t.status, t.planned_start_at, t.planned_end_at, t.started_at,
    t.loaded_at, t.delivered_at, t.cancelled_at, t.cancellation_party, t.cancellation_reason, t.vehicle_fit,
    t.delivery_code_verified_at, t.created_at,
    GREATEST(0, ps.max_delivery_code_attempts - t.delivery_code_attempts) AS code_attempts_left,
    (SELECT p.status FROM payments p WHERE p.collected_on_trip_id = t.id) AS cash_status,
    ${JOB_COLUMNS},
    s.recipient_name, s.recipient_phone, cu.full_name AS customer_name, cu.phone AS customer_phone,
    cr.average_rating AS customer_rating, cr.reviews_count AS customer_reviews, t.driver_id
  FROM trips t
  JOIN shipments s ON s.id = t.shipment_id
  JOIN price_quotes q ON q.id = t.price_quote_id
  JOIN users cu ON cu.id = s.customer_id
  LEFT JOIN user_ratings cr ON cr.user_id = s.customer_id
  CROSS JOIN platform_settings ps`;

function toPlace(row, prefix) {
  return {
    address: row[`${prefix}_address`],
    lat: Number(row[`${prefix}_lat`]),
    lng: Number(row[`${prefix}_lng`]),
    notes: row[`${prefix}_notes`],
  };
}

export function toJob(row) {
  return {
    shipmentId: row.shipment_id,
    cargoCategoryId: row.cargo_category_id,
    sizeOptionId: row.size_option_id,
    cargoDescription: row.cargo_description,
    itemCount: row.item_count,
    isFragile: row.is_fragile,
    weightKg: row.weight_kg === null ? null : Number(row.weight_kg),
    helpersCount: row.helpers_count,
    pickup: toPlace(row, 'pickup'),
    dropoff: toPlace(row, 'dropoff'),
    pickupType: row.pickup_type,
    pickupWindowStart: row.pickup_window_start,
    pickupWindowEnd: row.pickup_window_end,
    routeDistanceM: row.route_distance_m,
    routeDurationS: row.route_duration_s,
    paymentMethod: row.payment_method,
    farePaidBy: row.fare_paid_by,
    fareAmount: row.fare_amount,
    commissionAmount: row.commission_amount,
    driverEarning: row.driver_earning,
    cashToCollect: row.payment_method === 'cash' ? row.customer_amount : '0.00',
  };
}

export function toStop(row, order) {
  const job = toJob(row);
  delete job.pickup;
  delete job.helpersCount;
  delete job.pickupType;
  delete job.pickupWindowStart;
  delete job.pickupWindowEnd;
  return { order, ...job };
}

export const GROUP_TOTALS = `count(*) OVER w AS stops_count,
    sum(s.item_count) OVER w AS total_items,
    sum(s.weight_kg) OVER w AS total_weight,
    bool_or(s.is_fragile) OVER w AS any_fragile,
    sum(s.route_distance_m) OVER w AS total_distance,
    sum(s.route_duration_s) OVER w AS total_duration,
    sum(q.amount) OVER w AS total_fare,
    sum(round(q.amount * q.commission_rate, 2)) OVER w AS total_commission,
    sum(q.amount - round(q.amount * q.commission_rate, 2)) OVER w AS total_earning,
    COALESCE(sum(q.customer_amount) FILTER (WHERE s.payment_method = 'cash') OVER w, 0)::numeric(12,2) AS total_cash,
    COALESCE(sum(q.customer_amount) FILTER (WHERE s.payment_method = 'cash' AND s.fare_paid_by = 'sender') OVER w, 0)
      ::numeric(12,2) AS cash_at_pickup`;

export function toTrip(row) {
  const live = !FINISHED.includes(row.status);
  return {
    id: row.id,
    groupId: row.group_id,
    status: row.status,
    ...toJob(row),
    customer: {
      name: row.customer_name,
      phone: live ? row.customer_phone : null,
      rating: toRating(row.customer_rating, row.customer_reviews),
    },
    recipient: row.recipient_name ? { name: row.recipient_name, phone: live ? row.recipient_phone : null } : null,
    vehicleFit: row.vehicle_fit,
    cashStatus: row.cash_status,
    deliveryCodeVerified: row.delivery_code_verified_at !== null,
    deliveryCodeAttemptsLeft: row.code_attempts_left,
    plannedStartAt: row.planned_start_at,
    plannedEndAt: row.planned_end_at,
    startedAt: row.started_at,
    loadedAt: row.loaded_at,
    deliveredAt: row.delivered_at,
    cancelledAt: row.cancelled_at,
    cancellationParty: row.cancellation_party,
    cancellationReason: row.cancellation_reason,
    createdAt: row.created_at,
  };
}

export async function withPhotos(trip, baseUrl) {
  const { rows } = await query(
    'SELECT id, stage, storage_key, uploaded_at FROM trip_photos WHERE trip_id = $1 ORDER BY id',
    [trip.id],
  );
  const photos = { pickup: [], delivery: [] };
  for (const row of rows) {
    photos[row.stage].push({ id: row.id, url: imageUrl(row.storage_key, baseUrl), uploadedAt: row.uploaded_at });
  }
  return { ...trip, photos };
}

export async function groupOf(groupId, driverId) {
  const { rows } = await query(
    `SELECT t.id AS trip_id, t.status, t.delivery_code_verified_at, s.recipient_name, s.recipient_phone,
            ${JOB_COLUMNS}, ${GROUP_TOTALS}
     FROM trips t
     JOIN shipments s ON s.id = t.shipment_id
     JOIN price_quotes q ON q.id = t.price_quote_id
     WHERE t.group_id = $1 AND t.driver_id = $2
     WINDOW w AS ()
     ORDER BY s.delivery_sequence`,
    [groupId, driverId],
  );
  const first = rows[0];
  return {
    id: groupId,
    stopsCount: Number(first.stops_count),
    fareAmount: first.total_fare,
    commissionAmount: first.total_commission,
    driverEarning: first.total_earning,
    cashToCollect: first.total_cash,
    cashAtPickup: first.cash_at_pickup,
    stops: rows.map((row, i) => {
      const live = !FINISHED.includes(row.status);
      return {
        tripId: row.trip_id,
        status: row.status,
        ...toStop(row, i + 1),
        recipient: row.recipient_name ? { name: row.recipient_name, phone: live ? row.recipient_phone : null } : null,
        deliveryCodeVerified: row.delivery_code_verified_at !== null,
      };
    }),
  };
}

async function fullTrip(row, baseUrl) {
  const trip = {
    ...await withPhotos(toTrip(row), baseUrl),
    ...await reviewInfo('trip', row.id, row.driver_id),
    chat: await chatSummary('trip', row.id, row.driver_id),
    dispute: await disputeState(await disputeTrip({ query }, row.id), row.driver_id),
  };
  return row.group_id ? { ...trip, group: await groupOf(row.group_id, row.driver_id) } : { ...trip, group: null };
}

export async function loadTrip(id, driverId, baseUrl) {
  const { rows: [row] } = await query(`${TRIP_SQL} WHERE t.id = $1 AND t.driver_id = $2`, [id, driverId]);
  if (!row) {
    throw new AppError(404, 'NOT_FOUND', 'Trip not found');
  }
  return fullTrip(row, baseUrl);
}

export async function currentTrip(driverId, baseUrl) {
  const { rows: [row] } = await query(
    `${TRIP_SQL}
     WHERE t.driver_id = $1 AND t.status <> ALL($2::text[])
     ORDER BY (t.status = 'arrived_at_dropoff') DESC, (t.status <> 'assigned') DESC, t.planned_start_at,
              s.delivery_sequence NULLS FIRST, t.id
     LIMIT 1`,
    [driverId, FINISHED],
  );
  return row ? fullTrip(row, baseUrl) : null;
}

export async function listTrips(driverId, finished, limit, offset) {
  const { rows } = await query(
    `${TRIP_SQL}
     WHERE t.driver_id = $1 AND (t.status = ANY($2::text[])) = $3
     ORDER BY ${finished ? 't.created_at DESC, t.id DESC' : 't.planned_start_at, t.id'}
     LIMIT $4 OFFSET $5`,
    [driverId, FINISHED, finished, limit, offset],
  );
  return rows.map(toTrip);
}

export async function trackPoint(client, driverId, point, accuracy = null) {
  await client.query(
    `INSERT INTO trip_location_points (trip_id, location, recorded_at, accuracy_m)
     SELECT t.id, ${POINT_SQL('$2', '$3')}, now(), $4
     FROM trips t WHERE t.driver_id = $1 AND t.status = ANY($5::text[])`,
    [driverId, point.lng, point.lat, accuracy, EXECUTING],
  );
}

const TO_PICKUP = ['heading_to_pickup', 'arrived_at_pickup'];

export async function loadTracking(shipmentId) {
  const { rows: [row] } = await query(
    `SELECT s.status AS shipment_status, s.pickup_type, t.id AS trip_id, t.status AS trip_status,
            COALESCE(p.recorded_at, dp.location_updated_at) AS recorded_at,
            p.accuracy_m,
            ST_X(COALESCE(p.location, dp.current_location)::geometry) AS lng,
            ST_Y(COALESCE(p.location, dp.current_location)::geometry) AS lat,
            round(ST_Distance(COALESCE(p.location, dp.current_location),
              CASE WHEN t.status = ANY($3::text[]) OR t.status = 'assigned' THEN s.pickup_location
                   ELSE s.dropoff_location END))::int AS distance_m,
            COALESCE(p.recorded_at, dp.location_updated_at)
              < now() - make_interval(secs => ps.location_stale_seconds) AS is_stale
     FROM shipments s
     CROSS JOIN platform_settings ps
     LEFT JOIN trips t ON t.shipment_id = s.id AND t.status <> 'cancelled'
     LEFT JOIN driver_profiles dp ON dp.user_id = t.driver_id
       AND ((t.status = 'assigned' AND s.pickup_type = 'now') OR t.status = ANY($2::text[]))
     LEFT JOIN LATERAL (
       SELECT l.location, l.recorded_at, l.accuracy_m FROM trip_location_points l
       WHERE l.trip_id = t.id AND t.status = ANY($2::text[])
       ORDER BY l.recorded_at DESC, l.id DESC
       LIMIT 1
     ) p ON true
     WHERE s.id = $1`,
    [shipmentId, EXECUTING, TO_PICKUP],
  );
  const moving = EXECUTING.includes(row.trip_status);
  const assigned = row.trip_status === 'assigned' && row.pickup_type === 'now';
  let signal = null;
  if (moving || assigned) {
    signal = row.recorded_at && !row.is_stale ? 'live' : 'lost';
  }
  let nextStop = null;
  if (moving || assigned) {
    nextStop = TO_PICKUP.includes(row.trip_status) || assigned ? 'pickup' : 'dropoff';
  }
  return {
    shipmentStatus: row.shipment_status,
    tripId: row.trip_id,
    tripStatus: row.trip_status,
    signal,
    nextStop,
    driverLocation: row.recorded_at ? {
      lat: Number(row.lat),
      lng: Number(row.lng),
      accuracyM: row.accuracy_m === null ? null : Number(row.accuracy_m),
      recordedAt: row.recorded_at,
    } : null,
    distanceToNextStopM: row.recorded_at ? row.distance_m : null,
  };
}

export async function lockLiveTrip(client, shipmentId) {
  const { rows: [trip] } = await client.query(
    `SELECT t.id, t.status, ps.cancellation_fee
     FROM trips t CROSS JOIN platform_settings ps
     WHERE t.shipment_id = $1 AND t.status <> 'cancelled'
     FOR UPDATE OF t`,
    [shipmentId],
  );
  return trip || null;
}

export async function shipmentTrip(shipmentId) {
  const { rows: [row] } = await query(
    `SELECT t.id, t.status, t.driver_id, t.planned_start_at, t.started_at, t.loaded_at, t.delivered_at,
            u.full_name, u.phone, v.vehicle_type_id, v.plate_number, v.make, v.model, v.color,
            r.average_rating, r.reviews_count
     FROM trips t
     JOIN users u ON u.id = t.driver_id
     LEFT JOIN user_ratings r ON r.user_id = t.driver_id
     JOIN vehicles v ON v.id = t.vehicle_id
     WHERE t.shipment_id = $1 AND t.status <> 'cancelled'`,
    [shipmentId],
  );
  if (!row) {
    return null;
  }
  return {
    id: row.id,
    status: row.status,
    driver: {
      id: row.driver_id,
      name: row.full_name,
      phone: row.status === 'delivered' ? null : row.phone,
      rating: toRating(row.average_rating, row.reviews_count),
    },
    vehicle: {
      vehicleTypeId: row.vehicle_type_id,
      plateNumber: row.plate_number,
      make: row.make,
      model: row.model,
      color: row.color,
    },
    plannedStartAt: row.planned_start_at,
    startedAt: row.started_at,
    loadedAt: row.loaded_at,
    deliveredAt: row.delivered_at,
  };
}
