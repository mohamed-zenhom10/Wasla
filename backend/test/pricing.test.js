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

const { quoteParts, loadRatio, insertQuote } = await import('../src/lib/shipments.js');

const type = (base, km, kg, m3) => ({
  id: '1', base_fare: base, per_km_rate: km, helper_fee: '150.00', max_payload_kg: kg, cargo_volume_m3: m3,
});
const quarter = type('300.00', '15.00', '1500.000', '6.000');
const types = [
  type('180.00', '12.00', '1000', '4'), quarter, type('500.00', '25.00', '4000', '18'), type('900.00', '50.00', '10000', '40'),
];
const trip = { route_distance_m: 20000, helpers_count: 1 };
const price = (load, t = quarter, s = trip) => quoteParts(t, s, load).transport;

test('a full vehicle costs more than a half full one', () => {
  assert.equal(price({ weight: '1500', volume: null }), 72000);
  assert.equal(price({ weight: '750', volume: null }), 66000);
  assert.equal(quoteParts(quarter, trip, { weight: '750', volume: null }).standard, 60000);
});

test('the tighter of weight and volume decides the load', () => {
  assert.equal(loadRatio(quarter, '150', '6'), 1);
  assert.equal(loadRatio(quarter, '1500', '1'), 1);
  assert.equal(loadRatio(quarter, '9000', null), 1);
  assert.equal(loadRatio(quarter, null, null), null);
});

test('an unknown load is priced as half full and marked', () => {
  const parts = quoteParts(quarter, trip, { weight: null, volume: null });
  assert.equal(parts.transport, 66000);
  assert.equal(parts.details.loadKnown, false);
  assert.equal(parts.details.loadPct, 50);
});

test('distance raises the price and helpers stay separate', () => {
  const load = { weight: '500', volume: null };
  assert.ok(price(load, quarter, { ...trip, route_distance_m: 40000 }) > price(load));
  assert.equal(quoteParts(quarter, trip, load).helpers, 15000);
});

test('a bigger vehicle is never cheaper for the same cargo', () => {
  for (const km of [1, 5, 20, 100, 400]) {
    for (const weight of [1, 300, 1000]) {
      const prices = types.map((t) => price({ weight, volume: null }, t, { ...trip, route_distance_m: km * 1000 }));
      assert.deepEqual(prices, [...prices].sort((a, b) => a - b), `${km} km, ${weight} kg`);
    }
  }
});

test('the saved quote keeps the standard price next to the final one', async () => {
  let call;
  const client = { query: async (sql, values) => { call = { sql, values }; return { rows: [{ coupon_id: null }] }; } };
  const parts = quoteParts(quarter, trip, { weight: '1500', volume: null });
  await insertQuote(client, { ...parts, shipmentId: '9', type: quarter, helpersCount: 1, version: 1 });
  assert.match(call.sql, /'rules', \$13, \$4,/);
  assert.equal(call.values[12], '600.00');
  assert.equal(call.values[3], '720.00');
  assert.equal(call.values[8], '870.00');
});
