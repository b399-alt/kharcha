const mongoose = require('mongoose');

const MAX_PAGE_SIZE = 100;
const MAX_PAGE_OFFSET = 1_000_000;
const MAX_SEARCH_LENGTH = 100;

function escapeRegex(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function decodeCursor(value) {
  if (typeof value !== 'string' || value.length > 512 ||
      !/^[A-Za-z0-9_-]+$/.test(value)) {
    return null;
  }

  try {
    const decoded = JSON.parse(Buffer.from(value, 'base64url').toString('utf8'));
    if (!decoded || typeof decoded !== 'object' ||
        Object.keys(decoded).length !== 2 ||
        typeof decoded.date !== 'string' ||
        !Number.isFinite(Date.parse(decoded.date)) ||
        !mongoose.isValidObjectId(decoded.id)) {
      return null;
    }
    return { date: new Date(decoded.date), id: new mongoose.Types.ObjectId(decoded.id) };
  } catch {
    return null;
  }
}

function encodeCursor(transaction) {
  return Buffer.from(JSON.stringify({
    date: transaction.date.toISOString(),
    id: transaction._id.toString(),
  })).toString('base64url');
}

function parseTransactionQuery(query) {
  const allowed = new Set(['limit', 'skip', 'after', 'q']);
  if (Object.keys(query).some((key) => !allowed.has(key))) {
    return { error: 'Unsupported transaction query parameter.' };
  }

  const limit = query.limit === undefined ? 100 : Number(query.limit);
  const skip = query.skip === undefined ? 0 : Number(query.skip);
  if (!Number.isInteger(limit) || limit < 1 || limit > MAX_PAGE_SIZE ||
      !Number.isInteger(skip) || skip < 0 || skip > MAX_PAGE_OFFSET) {
    return { error: `limit must be 1-${MAX_PAGE_SIZE}; skip must be 0-${MAX_PAGE_OFFSET}.` };
  }
  if (query.after !== undefined && (skip !== 0 || !decodeCursor(query.after))) {
    return { error: 'after must be a valid cursor and cannot be combined with skip.' };
  }
  if (query.q !== undefined &&
      (typeof query.q !== 'string' || query.q.trim().length > MAX_SEARCH_LENGTH)) {
    return { error: `q must be no longer than ${MAX_SEARCH_LENGTH} characters.` };
  }

  const search = typeof query.q === 'string' ? query.q.trim() : '';
  const filter = {};
  if (search) {
    const expression = new RegExp(escapeRegex(search), 'i');
    filter.$or = [
      { placeName: expression },
      { area: expression },
      { category: expression },
    ];
  }
  return {
    filter,
    limit,
    skip,
    cursor: query.after === undefined ? null : decodeCursor(query.after),
    search,
  };
}

module.exports = {
  encodeCursor,
  parseTransactionQuery,
};
