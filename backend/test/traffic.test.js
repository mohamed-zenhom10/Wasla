import assert from 'node:assert/strict';
import test from 'node:test';

process.env.NODE_ENV = 'test';
process.env.DB_HOST ||= 'localhost';
process.env.DB_PORT ||= '5432';
process.env.DB_NAME ||= 'wasla';
process.env.DB_USER ||= 'wasla_app';
process.env.DB_PASSWORD ||= 'test';
process.env.JWT_SECRET ||= 'test-secret-with-more-than-thirty-two-characters';
process.env.NATIONAL_ID_KEY ||= 'test-national-id-key-with-more-than-32-characters';

const { trafficDelay } = await import('../src/lib/traffic.js');
const { quoteParts } = await import('../src/lib/shipments.js');

const shipment = {
  pickup_lat: '30.06', pickup_lng: '31.24', dropoff_lat: '30.04', dropoff_lng: '31.18', route_distance_m: 20000, helpers_count: 0,
};
const answer = (actual, clear) => async () => ({
  ok: true,
  json: async () => ({ routes: [{ summary: { travelTimeInSeconds: actual, noTrafficTravelTimeInSeconds: clear } }] }),
});

test('the delay is the extra time over a clear road', async () => {
  assert.equal(await trafficDelay(shipment, null, { key: 'k', fetchImpl: answer(1500, 1000) }), 0.5);
  assert.equal(await trafficDelay(shipment, null, { key: 'k', fetchImpl: answer(900, 1000) }), 0);
});

test('a scheduled trip asks about its own pickup time', async () => {
  let url;
  const fetchImpl = async (u) => { url = new URL(u); return answer(1, 1)(); };
  await trafficDelay(shipment, '2027-01-05T15:00:00Z', { key: 'k', fetchImpl });
  assert.equal(url.searchParams.get('departAt'), '2027-01-05T15:00:00.000Z');
  assert.match(url.pathname, /30\.06,31\.24:30\.04,31\.18/);
});

test('pricing goes on without traffic when the map service fails', async () => {
  const fail = async () => { throw new Error('offline'); };
  assert.equal(await trafficDelay(shipment, null, { key: '' }), null);
  assert.equal(await trafficDelay(shipment, null, { key: 'k', fetchImpl: fail }), null);
  assert.equal(await trafficDelay(shipment, null, { key: 'k', fetchImpl: async () => ({ ok: false, status: 429 }) }), null);
  assert.equal(await trafficDelay(shipment, null, { key: 'k', fetchImpl: answer(undefined, undefined) }), null);
});

test('traffic raises the price up to 15% and no more', () => {
  const type = { base_fare: '300.00', per_km_rate: '15.00', helper_fee: '0', max_payload_kg: '1500', cargo_volume_m3: '6' };
  const price = (delay) => quoteParts(type, shipment, { weight: '750', volume: null }, delay).transport;
  assert.equal(price(null), 66000);
  assert.equal(price(0), 66000);
  assert.equal(price(0.5), 70500);
  assert.equal(price(1), 75000);
  assert.equal(price(5), 75000);
});
