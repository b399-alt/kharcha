const express = require('express');
const path = require('node:path');
const cors = require('cors');
const helmet = require('helmet');
const { createHash } = require('node:crypto');
const { ipKeyGenerator, rateLimit } = require('express-rate-limit');
const jwt = require('jsonwebtoken');
const authRoutes = require('./routes/auth');
const transactionRoutes = require('./routes/transactions');
const geocodingRoutes = require('./routes/geocoding');
const brotliJson = require('./middleware/brotliJson');
const { requestLogger } = require('./utils/logger');
const { createRateLimitStore, getRedisStatus } = require('./utils/redis');
const { TOKEN_AUDIENCE, TOKEN_ISSUER } = require('./utils/session_tokens');
const { requestTelemetry } = require('./utils/telemetry');

const trustProxyHops = Number(process.env.TRUST_PROXY_HOPS ?? '1');
if (!Number.isInteger(trustProxyHops) || trustProxyHops < 0 || trustProxyHops > 10) {
  throw new Error('TRUST_PROXY_HOPS must be an integer between 0 and 10.');
}

// Mobile networks put many customers behind one address, so signed-in requests
// are counted per account. Only a genuine token counts; anything else falls
// back to the address.
function accountOrAddress(req) {
  const header = req.headers.authorization ?? '';
  if (header.startsWith('Bearer ')) {
    try {
      const { sub } = jwt.verify(header.slice(7), process.env.JWT_SECRET, {
        issuer: TOKEN_ISSUER,
        audience: TOKEN_AUDIENCE,
        algorithms: ['HS256'],
      });
      if (typeof sub === 'string') return `user:${sub}`;
    } catch {
      // Count it against the address instead.
    }
  }
  return ipKeyGenerator(req.ip ?? '');
}

function loginEmail(req) {
  const email = req.body?.email;
  const value = typeof email === 'string' ? email.toLowerCase().trim() : '';
  return createHash('sha256').update(value).digest('hex');
}

function makeRateLimit(name, windowMs, limit, message, extra = {}) {
  const options = {
    windowMs,
    limit,
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    passOnStoreError: false,
    message: { error: message },
    ...extra,
  };
  const store = createRateLimitStore(name);
  if (store) options.store = store;
  return rateLimit(options);
}

function createApp() {
  const app = express();
  app.set('trust proxy', trustProxyHops);
  app.use(requestLogger);
  app.use(helmet());
  app.use((req, res, next) => {
    const isHealthProbe = (req.method === 'GET' || req.method === 'HEAD') &&
      req.path === '/health';
    if (process.env.NODE_ENV === 'production' && !req.secure && !isHealthProbe) {
      req.log.warn('Rejected non-HTTPS request.');
      return res.status(426).json({ error: 'HTTPS is required.' });
    }
    return next();
  });

  const allowedOrigins = new Set(
    (process.env.CORS_ORIGINS ?? '')
      .split(',')
      .map((origin) => origin.trim())
      .filter(Boolean),
  );
  app.use(cors({
    origin(origin, callback) {
      if (!origin || allowedOrigins.has(origin)) return callback(null, true);
      return callback(null, false);
    },
    methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'Idempotency-Key', 'X-Request-Id'],
    exposedHeaders: ['X-Request-Id', 'RateLimit', 'RateLimit-Policy'],
  }));

  app.use('/api', makeRateLimit(
    'api',
    15 * 60 * 1000,
    600,
    'Too many API requests. Try again later.',
    { keyGenerator: accountOrAddress },
  ));
  app.use('/api/auth/login', makeRateLimit(
    'auth-login',
    15 * 60 * 1000,
    10,
    'Too many authentication attempts. Try again later.',
    // Only failures count, so people sharing an address can all sign in.
    { skipSuccessfulRequests: true },
  ));
  app.use('/api/auth/refresh', makeRateLimit(
    'auth-refresh',
    15 * 60 * 1000,
    // Refresh tokens can't be guessed; this only limits load.
    300,
    'Too many refresh attempts. Try again later.',
  ));
  app.use('/api/auth/signup', makeRateLimit(
    'auth-signup',
    60 * 60 * 1000,
    5,
    'Too many signup attempts. Try again later.',
  ));
  app.use('/api/auth/forgot-password', makeRateLimit(
    'auth-forgot-password',
    60 * 60 * 1000,
    5,
    'Too many password-reset requests. Try again later.',
  ));
  app.use('/api/auth/resend-verification', makeRateLimit(
    'auth-resend-verification',
    60 * 60 * 1000,
    5,
    'Too many verification email requests. Try again later.',
  ));
  app.use('/api/auth/reset-password', makeRateLimit(
    'auth-reset-password',
    15 * 60 * 1000,
    10,
    'Too many password-reset attempts. Try again later.',
  ));
  // Only these carry a profile photo; everything else is small.
  app.use(['/api/auth/photo', '/api/auth/signup'], express.json({ limit: '2mb' }));
  app.use(express.json({ limit: '32kb' }));
  app.use(express.urlencoded({ extended: false, limit: '32kb' }));

  // Guessing one account's password from many addresses.
  app.use('/api/auth/login', makeRateLimit(
    'auth-login-account',
    15 * 60 * 1000,
    30,
    'Too many authentication attempts. Try again later.',
    { keyGenerator: loginEmail, skipSuccessfulRequests: true },
  ));
  // Guessing the current password from a borrowed, signed-in phone.
  const passwordCheckLimit = makeRateLimit(
    'auth-password-check',
    15 * 60 * 1000,
    20,
    'Too many password attempts. Try again later.',
    { keyGenerator: accountOrAddress, skipSuccessfulRequests: true },
  );
  app.use(['/api/auth/password', '/api/auth/account'], passwordCheckLimit);

  // Personal and financial data must not linger in any cache.
  app.use('/api', (_req, res, next) => {
    res.setHeader('Cache-Control', 'no-store');
    next();
  });
  app.use(brotliJson);
  app.use(requestTelemetry);

  app.use(express.static(path.join(__dirname, 'public'), {
    extensions: ['html'],
  }));
  app.get('/privacy-policy', (_req, res) => res.sendFile(
    path.join(__dirname, 'public', 'privacy-policy.html'),
  ));
  app.get('/delete-account', (_req, res) => res.sendFile(
    path.join(__dirname, 'public', 'delete-account.html'),
  ));

  app.get('/', (_req, res) => {
    res.json({ status: 'ok', service: 'kharcha-server' });
  });
  app.get('/health', (_req, res) => {
    const mongoose = require('mongoose');
    const databaseReady = mongoose.connection.readyState === 1;
    const redis = getRedisStatus();
    const ready = databaseReady && (!redis.configured || redis.ready);
    return res.status(ready ? 200 : 503).json({
      status: ready ? 'ok' : 'unavailable',
      database: databaseReady ? 'connected' : 'disconnected',
      redis: !redis.configured ? 'disabled' : redis.ready ? 'connected' : 'disconnected',
    });
  });

  app.use('/api/auth', authRoutes);
  app.use('/api/transactions', transactionRoutes);
  app.use('/api/geocoding', geocodingRoutes);

  app.use((_req, res) => res.status(404).json({ error: 'Not found.' }));

  app.use((error, req, res, next) => {
    if (res.headersSent) return next(error);
    if (error.type === 'entity.too.large') {
      return res.status(413).json({ error: 'Request body is too large.' });
    }
    if (error.type === 'entity.parse.failed') {
      return res.status(400).json({ error: 'Request body must be valid JSON.' });
    }
    if (error.name === 'ValidationError' || error.name === 'CastError') {
      return res.status(400).json({ error: 'Request data is invalid.' });
    }
    if (error.statusCode === 503) {
      req.log.error({ errorType: error.name ?? 'Error' }, 'A required service failed.');
      return res.status(503).json({ error: 'Temporarily unavailable. Try again later.' });
    }
    // Malformed requests rejected by Express itself, such as a bad URL.
    if (error.status >= 400 && error.status < 500) {
      return res.status(error.status).json({ error: 'The request is invalid.' });
    }
    req.log.error({ errorType: error.name ?? 'Error' }, 'Unhandled API error.');
    return res.status(500).json({ error: 'Internal server error.' });
  });

  return app;
}

module.exports = { createApp };
