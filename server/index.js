require('dotenv').config();

const http = require('node:http');
const { logger } = require('./utils/logger');
const { closeRedis, connectRedis } = require('./utils/redis');
const { startTelemetry, stopTelemetry } = require('./utils/telemetry');

const mongoUri = process.env.MONGODB_URI;
const port = Number(process.env.PORT || 4000);

function configError(message) {
  const error = new Error(message);
  error.isConfigError = true;
  return error;
}

function timeoutFromEnv(name, fallback) {
  const value = Number(process.env[name] ?? fallback);
  if (!Number.isInteger(value) || value < 1_000 || value > 120_000) {
    throw configError(`${name} must be an integer between 1000 and 120000.`);
  }
  return value;
}

async function start() {
  if (!['development', 'test', 'production'].includes(process.env.NODE_ENV)) {
    throw configError('NODE_ENV must be explicitly set to development, test, or production.');
  }
  if (process.env.NODE_ENV === 'production' &&
      process.env.TRUST_PROXY_HOPS === undefined) {
    throw configError(
      'TRUST_PROXY_HOPS must be explicitly set to the trusted production proxy chain length.',
    );
  }
  if (process.env.NODE_ENV === 'production') {
    const publicUrl = process.env.KHARCHA_PUBLIC_API_URL;
    if (!publicUrl) {
      throw configError('KHARCHA_PUBLIC_API_URL is required in production.');
    }
    let parsedPublicUrl;
    try {
      parsedPublicUrl = new URL(publicUrl);
    } catch {
      throw configError('KHARCHA_PUBLIC_API_URL must be a valid HTTPS URL.');
    }
    if (parsedPublicUrl.protocol !== 'https:' ||
        parsedPublicUrl.username || parsedPublicUrl.password ||
        parsedPublicUrl.search || parsedPublicUrl.hash) {
      throw configError('KHARCHA_PUBLIC_API_URL must be an HTTPS URL without credentials or fragments.');
    }
    const hasBrevoKey = Boolean(process.env.BREVO_API_KEY);
    const hasEmailFrom = Boolean(process.env.EMAIL_FROM);
    const hasWebhookUrl = Boolean(process.env.EMAIL_WEBHOOK_URL);

    if (hasBrevoKey || hasEmailFrom) {
      if (!hasBrevoKey) {
        throw configError('BREVO_API_KEY is required when EMAIL_FROM is set.');
      }
      if (!hasEmailFrom ||
          !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(process.env.EMAIL_FROM.trim())) {
        throw configError('EMAIL_FROM must be a valid verified sender email address for Brevo.');
      }
      if (process.env.BREVO_API_URL) {
        let parsedBrevoUrl;
        try {
          parsedBrevoUrl = new URL(process.env.BREVO_API_URL);
        } catch {
          throw configError('BREVO_API_URL must be a valid HTTPS URL.');
        }
        if (parsedBrevoUrl.protocol !== 'https:' ||
            parsedBrevoUrl.username || parsedBrevoUrl.password) {
          throw configError('BREVO_API_URL must be an HTTPS URL without embedded credentials in production.');
        }
      }
    } else if (hasWebhookUrl) {
      let parsedWebhookUrl;
      try {
        parsedWebhookUrl = new URL(process.env.EMAIL_WEBHOOK_URL);
      } catch {
        throw configError('EMAIL_WEBHOOK_URL must be a valid HTTPS URL.');
      }
      if (parsedWebhookUrl.protocol !== 'https:' ||
          parsedWebhookUrl.username || parsedWebhookUrl.password) {
        throw configError('EMAIL_WEBHOOK_URL must be an HTTPS URL without embedded credentials in production.');
      }
    } else {
      throw configError(
        'Configure either BREVO_API_KEY + EMAIL_FROM or EMAIL_WEBHOOK_URL in production for verification and password reset.',
      );
    }
  }
  if (!mongoUri) {
    throw configError('MONGODB_URI is not set. Add it to server/.env (see .env.example).');
  }
  if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 32 ||
      process.env.JWT_SECRET.startsWith('replace-with-')) {
    throw configError('JWT_SECRET must be at least 32 characters (see .env.example).');
  }
  if (!Number.isInteger(port) || port < 1 || port > 65_535) {
    throw configError('PORT must be a valid TCP port.');
  }

  await startTelemetry();
  await connectRedis();
  const mongoose = require('mongoose');
  await mongoose.connect(mongoUri, {
    serverSelectionTimeoutMS: 10_000,
    socketTimeoutMS: timeoutFromEnv('API_SOCKET_TIMEOUT_MS', 60_000),
    maxPoolSize: 10,
    // Keep a connection open so quiet periods don't add a reconnect delay.
    minPoolSize: 1,
    autoIndex: process.env.MONGOOSE_AUTO_INDEX !== 'false',
  });

  const { createApp } = require('./app');
  const Transaction = require('./models/Transaction');
  await Promise.all([
    Transaction.collection.createIndex({ userId: 1, date: -1, _id: -1 }),
    Transaction.collection.createIndex(
      { userId: 1, idempotencyKey: 1 },
      {
        unique: true,
        partialFilterExpression: { idempotencyKey: { $type: 'string' } },
      },
    ),
  ]);
  const server = http.createServer(createApp());
  server.headersTimeout = timeoutFromEnv('API_HEADERS_TIMEOUT_MS', 10_000);
  server.requestTimeout = timeoutFromEnv('API_REQUEST_TIMEOUT_MS', 30_000);
  server.keepAliveTimeout = 5_000;
  server.timeout = timeoutFromEnv('API_SOCKET_TIMEOUT_MS', 60_000);

  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, resolve);
  });
  logger.info({ port }, 'Kharcha API is ready.');

  let shuttingDown = false;
  async function shutdown(signal) {
    if (shuttingDown) return;
    shuttingDown = true;
    logger.info({ signal }, 'Shutting down Kharcha API.');
    const closeServer = new Promise((resolve) => server.close(resolve));
    await Promise.allSettled([closeServer, mongoose.disconnect(), closeRedis()]);
    await stopTelemetry();
  }

  process.once('SIGINT', () => shutdown('SIGINT'));
  process.once('SIGTERM', () => shutdown('SIGTERM'));
  return server;
}

if (require.main === module) {
  start().catch((error) => {
    logger.fatal(
      {
        errorType: error.name ?? 'Error',
        ...(error.isConfigError ? { reason: error.message } : {}),
      },
      'Kharcha API startup failed.',
    );
    Promise.allSettled([closeRedis(), stopTelemetry()])
      .finally(() => {
        process.exitCode = 1;
      });
  });
}

module.exports = { start };
