const { createHash } = require('node:crypto');
const { getRedisClient } = require('./redis');
const { logger } = require('./logger');

const CACHE_TTL_SECONDS = 5;

function versionKey(userId) {
  return `kharcha:transactions:version:${userId}`;
}

function listKey(userId, version, query) {
  const queryHash = createHash('sha256')
    .update(JSON.stringify(query))
    .digest('hex');
  return `kharcha:transactions:list:${userId}:${version}:${queryHash}`;
}

async function getVersionedList(userId, query) {
  const client = getRedisClient();
  if (!client) return { key: null, value: null };

  try {
    const version = (await client.get(versionKey(userId))) ?? '0';
    const key = listKey(userId, version, query);
    const value = await client.get(key);
    return { key, value: value === null ? null : JSON.parse(value) };
  } catch (error) {
    logger.warn({ errorType: error.name }, 'Transaction cache read failed.');
    return { key: null, value: null };
  }
}

async function setVersionedList(key, value) {
  const client = getRedisClient();
  if (!client || !key) return;
  try {
    await client.set(key, JSON.stringify(value), { EX: CACHE_TTL_SECONDS });
  } catch (error) {
    logger.warn({ errorType: error.name }, 'Transaction cache write failed.');
  }
}

async function invalidateTransactionLists(userId) {
  const client = getRedisClient();
  if (!client) return;
  try {
    const key = versionKey(userId);
    await client.multi().incr(key).expire(key, 60 * 60).exec();
  } catch (error) {
    logger.error(
      { errorType: error.name, userId: String(userId) },
      'Transaction cache invalidation failed.',
    );
  }
}

module.exports = {
  invalidateTransactionLists,
  getVersionedList,
  setVersionedList,
};
