const express = require('express');
const { createHash } = require('node:crypto');
const { withoutPhoto: requireAuth } = require('../middleware/requireAuth');
const { logger } = require('../utils/logger');
const { getRedisClient, getRedisStatus } = require('../utils/redis');

const router = express.Router();
router.use(requireAuth);

const endpoint = new URL(
  process.env.NOMINATIM_REVERSE_URL ??
    'https://nominatim.openstreetmap.org/reverse',
);
if (endpoint.protocol !== 'https:' || endpoint.username || endpoint.password) {
  throw new Error('NOMINATIM_REVERSE_URL must be an HTTPS URL without credentials.');
}

const userAgent = process.env.NOMINATIM_USER_AGENT ??
  'Kharcha/1.0.0 (Android expense tracker; com.shubham.np.kharcha2)';
if (/[\r\n]/.test(userAgent)) {
  throw new Error('NOMINATIM_USER_AGENT must be a single-line application identifier.');
}

const MEMORY_CACHE_TTL_MS = 24 * 60 * 60 * 1000;
const REDIS_CACHE_TTL_SECONDS = 7 * 24 * 60 * 60;
const NOMINATIM_INTERVAL_MS = 1_100;
const RATE_LIMIT_WAIT_MS = 20_000;
const memoryCache = new Map();
let nextLocalRequestAt = 0;
let localQueue = Promise.resolve();
let localQueueLength = 0;

function delay(milliseconds) {
  return new Promise((resolve) => setTimeout(resolve, milliseconds));
}

async function acquireNominatimSlot() {
  const redisStatus = getRedisStatus();
  if (redisStatus.configured) {
    const client = getRedisClient();
    if (!client) throw new Error('Shared geocoding rate-limit store is unavailable.');

    const deadline = Date.now() + RATE_LIMIT_WAIT_MS;
    while (Date.now() < deadline) {
      const acquired = await client.set(
        'kharcha:nominatim:request-slot',
        '1',
        { NX: true, PX: NOMINATIM_INTERVAL_MS },
      );
      if (acquired) return;
      await delay(50);
    }
    throw new Error('The geocoding request queue is full.');
  }

  // Fail quickly rather than queue lookups the caller has stopped waiting for.
  if (localQueueLength * NOMINATIM_INTERVAL_MS >= RATE_LIMIT_WAIT_MS) {
    throw new Error('The geocoding request queue is full.');
  }
  localQueueLength++;
  const previous = localQueue;
  let release;
  localQueue = new Promise((resolve) => {
    release = resolve;
  });
  await previous;
  try {
    const wait = nextLocalRequestAt - Date.now();
    if (wait > 0) await delay(wait);
    nextLocalRequestAt = Date.now() + NOMINATIM_INTERVAL_MS;
  } finally {
    localQueueLength--;
    release();
  }
}

function cacheKey(lat, lng) {
  const roundedCoordinates = `${lat.toFixed(5)},${lng.toFixed(5)}`;
  const hash = createHash('sha256').update(roundedCoordinates).digest('hex');
  return `kharcha:geocoding:v2:${hash}`;
}

function getMemoryCache(key) {
  const entry = memoryCache.get(key);
  if (!entry) return null;
  if (entry.expiresAt <= Date.now()) {
    memoryCache.delete(key);
    return null;
  }
  return entry.value;
}

function setMemoryCache(key, value) {
  if (memoryCache.size >= 1_000) {
    const oldestKey = memoryCache.keys().next().value;
    if (oldestKey !== undefined) memoryCache.delete(oldestKey);
  }
  memoryCache.set(key, {
    value,
    expiresAt: Date.now() + MEMORY_CACHE_TTL_MS,
  });
}

async function getCachedPlace(key) {
  const localValue = getMemoryCache(key);
  if (localValue) return localValue;

  const client = getRedisClient();
  if (!client) return null;
  try {
    const value = await client.get(key);
    if (value === null) return null;
    const place = JSON.parse(value);
    setMemoryCache(key, place);
    return place;
  } catch (error) {
    logger.warn({ errorType: error.name }, 'Geocoding cache read failed.');
    return null;
  }
}

async function cachePlace(key, place) {
  setMemoryCache(key, place);
  const client = getRedisClient();
  if (!client) return;
  try {
    await client.set(key, JSON.stringify(place), {
      EX: REDIS_CACHE_TTL_SECONDS,
    });
  } catch (error) {
    logger.warn({ errorType: error.name }, 'Geocoding cache write failed.');
  }
}

const FOOD_AMENITIES = new Set([
  'restaurant', 'cafe', 'fast_food', 'food_court', 'bar', 'pub', 'biergarten',
  'ice_cream',
]);
const TRANSPORT_AMENITIES = new Set([
  'fuel', 'parking', 'taxi', 'bus_station', 'car_rental', 'charging_station',
  'motorcycle_parking', 'bicycle_rental', 'car_wash', 'ferry_terminal',
]);
const FOOD_SHOPS = new Set(['bakery', 'pastry', 'confectionery', 'coffee', 'tea']);
const GROCERY_SHOPS = new Set([
  'supermarket', 'convenience', 'greengrocer', 'butcher', 'grocery', 'dairy',
  'farm', 'general', 'seafood', 'spices', 'beverages', 'alcohol', 'wholesale',
]);
const TRANSPORT_SHOPS = new Set([
  'car_repair', 'motorcycle_repair', 'car_parts', 'tyres',
]);

// Maps an OpenStreetMap tag to one of the app's expense categories.
function expenseCategory(category, type) {
  if (category === 'shop') {
    if (FOOD_SHOPS.has(type)) return 'food';
    if (GROCERY_SHOPS.has(type)) return 'grocery';
    if (TRANSPORT_SHOPS.has(type)) return 'transport';
    return 'shopping';
  }
  if (category === 'amenity') {
    if (FOOD_AMENITIES.has(type)) return 'food';
    if (TRANSPORT_AMENITIES.has(type)) return 'transport';
    if (type === 'marketplace') return 'grocery';
  }
  if (category === 'aeroway') return 'transport';
  return 'other';
}

function parsePlace(data) {
  if (!data || typeof data !== 'object' || data.error) return null;
  const address = data.address && typeof data.address === 'object'
    ? data.address
    : {};
  const nonPoiCategories = new Set([
    'place',
    'boundary',
    'highway',
    'landuse',
    'natural',
    'waterway',
    'railway',
  ]);
  const category = typeof data.category === 'string' ? data.category.trim() : '';
  const rawName = typeof data.name === 'string' ? data.name.trim() : '';
  const isPoi = rawName.length > 0 && !nonPoiCategories.has(category);
  const road = typeof address.road === 'string' ? address.road.trim() : '';
  const placeName = isPoi ? rawName : road;
  if (!placeName) return null;

  const locality = [
    address.neighbourhood,
    address.suburb,
    address.city_district,
  ].find((value) => typeof value === 'string' && value.trim().length > 0) ?? '';
  const city = typeof address.city === 'string' ? address.city.trim() : '';
  const area = [locality.trim(), city].filter(Boolean).join(', ');
  return {
    placeName,
    area: area || 'Kathmandu Valley',
    category: isPoi ? expenseCategory(category, data.type) : 'other',
  };
}

router.get('/autocomplete', async (req, res) => {
  const query = typeof req.query.query === 'string'
    ? req.query.query.trim()
    : '';
  if (query.length < 2 || query.length > 120) {
    return res.status(400).json({ error: 'A place query of 2 to 120 characters is required.' });
  }

  const normalizedQuery = query.toLocaleLowerCase('en');
  const key = `kharcha:autocomplete:${createHash('sha256')
    .update(normalizedQuery)
    .digest('hex')}`;
  const cached = await getCachedPlace(key);
  if (cached) return res.json({ suggestions: cached });

  try {
    const lookupUrl = new URL('https://photon.komoot.io/api/');
    lookupUrl.searchParams.set('q', `${query}, Nepal`);
    lookupUrl.searchParams.set('lat', '27.7172');
    lookupUrl.searchParams.set('lon', '85.324');
    lookupUrl.searchParams.set('lang', 'en');
    lookupUrl.searchParams.set('limit', '5');

    const response = await fetch(lookupUrl, {
      headers: {
        Accept: 'application/json',
        'User-Agent': userAgent,
      },
      signal: AbortSignal.timeout(8_000),
    });
    if (!response.ok) {
      return res.status(502).json({ error: 'Place lookup is temporarily unavailable.' });
    }
    const data = await response.json();
    const suggestions = Array.isArray(data.features)
      ? data.features
          .slice(0, 5)
          .map((feature) => {
            const place = feature?.properties;
            if (!place || typeof place !== 'object') return null;
            return {
            placeName:
              (typeof place.name === 'string' && place.name.trim()) ||
              (typeof place.street === 'string' && place.street.trim()) ||
              '',
            area:
              [
                place.suburb,
                place.district,
                place.city,
                place.state,
              ].find(
                (value) => typeof value === 'string' && value.trim(),
              ) ?? '',
            placeId: null,
            };
          })
          .filter((place) => place?.placeName)
      : [];
    await cachePlace(key, suggestions);
    return res.json({ suggestions });
  } catch (error) {
    req.log.warn({ errorType: error.name }, 'Photon place autocomplete failed.');
    return res.status(503).json({ error: 'Place lookup is temporarily unavailable.' });
  }
});

router.get('/reverse', async (req, res, next) => {
  const allowedKeys = new Set(['lat', 'lng']);
  if (Object.keys(req.query).some((key) => !allowedKeys.has(key)) ||
      typeof req.query.lat !== 'string' || typeof req.query.lng !== 'string') {
    return res.status(400).json({ error: 'Valid latitude and longitude are required.' });
  }

  const lat = Number(req.query.lat);
  const lng = Number(req.query.lng);
  if (!Number.isFinite(lat) || lat < -90 || lat > 90 ||
      !Number.isFinite(lng) || lng < -180 || lng > 180) {
    return res.status(400).json({ error: 'Valid latitude and longitude are required.' });
  }

  const key = cacheKey(lat, lng);
  const cached = await getCachedPlace(key);
  if (cached) return res.json(cached);

  try {
    await acquireNominatimSlot();
  } catch (error) {
    req.log.error({ errorType: error.name }, 'Could not acquire a geocoding request slot.');
    return res.status(503).json({ error: 'Place lookup is temporarily unavailable.' });
  }

  const lookupUrl = new URL(endpoint);
  lookupUrl.searchParams.set('format', 'jsonv2');
  lookupUrl.searchParams.set('lat', String(lat));
  lookupUrl.searchParams.set('lon', String(lng));
  lookupUrl.searchParams.set('zoom', '18');
  lookupUrl.searchParams.set('addressdetails', '1');
  lookupUrl.searchParams.set('accept-language', 'en');

  try {
    const response = await fetch(lookupUrl, {
      headers: {
        Accept: 'application/json',
        'User-Agent': userAgent,
      },
      signal: AbortSignal.timeout(8_000),
    });
    if (!response.ok) {
      req.log.warn(
        { statusCode: response.status },
        'The geocoding provider returned an error.',
      );
      return res.status(502).json({ error: 'Place lookup is temporarily unavailable.' });
    }

    const place = parsePlace(await response.json());
    if (!place) return res.status(404).json({ error: 'No named place was found.' });
    await cachePlace(key, place);
    return res.json(place);
  } catch (error) {
    if (error.name === 'AbortError' || error.name === 'TimeoutError') {
      req.log.warn({ errorType: error.name }, 'The geocoding provider timed out.');
      return res.status(504).json({ error: 'Place lookup timed out.' });
    }
    req.log.error({ errorType: error.name }, 'The geocoding provider request failed.');
    return next(error);
  }
});

module.exports = router;
