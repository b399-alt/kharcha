const { createClient } = require('redis');
const { RedisStore } = require('rate-limit-redis');
const { logger } = require('./logger');

let client;

async function connectRedis() {
  const url = process.env.REDIS_URL;
  if (!url) {
    logger.warn(
      { setting: 'REDIS_URL' },
      'Redis cache and distributed rate limiting are disabled.',
    );
    return null;
  }

  client = createClient({ url });
  client.on('error', (error) => {
    logger.error({ errorType: error.name }, 'Redis connection error.');
  });
  await client.connect();
  logger.info('Redis connection established.');
  return client;
}

function getRedisClient() {
  return client?.isReady ? client : null;
}

function getRedisStatus() {
  return {
    configured: Boolean(process.env.REDIS_URL),
    ready: Boolean(client?.isReady),
  };
}

function createRateLimitStore(prefix) {
  if (!client) return undefined;
  return new RedisStore({
    prefix: `kharcha:ratelimit:${prefix}:`,
    sendCommand: (...args) => client.sendCommand(args),
  });
}

async function closeRedis() {
  if (client?.isOpen) await client.quit();
  client = undefined;
}

module.exports = {
  closeRedis,
  connectRedis,
  createRateLimitStore,
  getRedisClient,
  getRedisStatus,
};
