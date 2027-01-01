import config from '../config.js';

const TIMEOUT_MS = 4000;

// How much longer the trip takes because of traffic: 0 is a clear road, 1 is double the time.
// Returns null when the map service has no key or no answer, so pricing never stops because of it.
export async function trafficDelay(shipment, departAt = null, { key = config.tomtomApiKey, fetchImpl = fetch } = {}) {
  if (!key) {
    return null;
  }
  const points = `${Number(shipment.pickup_lat)},${Number(shipment.pickup_lng)}`
    + `:${Number(shipment.dropoff_lat)},${Number(shipment.dropoff_lng)}`;
  const params = new URLSearchParams({
    key, traffic: 'true', travelMode: 'car', computeTravelTimeFor: 'all', routeRepresentation: 'summaryOnly',
  });
  if (departAt) {
    params.set('departAt', new Date(departAt).toISOString());
  }
  try {
    const response = await fetchImpl(
      `https://api.tomtom.com/routing/1/calculateRoute/${points}/json?${params}`,
      { signal: AbortSignal.timeout(TIMEOUT_MS) },
    );
    if (!response.ok) {
      console.warn(`Traffic not available for pricing: HTTP ${response.status}`);
      return null;
    }
    const summary = (await response.json()).routes?.[0]?.summary;
    const clear = summary?.noTrafficTravelTimeInSeconds;
    const actual = summary?.travelTimeInSeconds;
    if (!(clear > 0) || !(actual > 0)) {
      return null;
    }
    return Math.max(0, (actual - clear) / clear);
  } catch (err) {
    console.warn(`Traffic not available for pricing: ${err.name}`);
    return null;
  }
}
