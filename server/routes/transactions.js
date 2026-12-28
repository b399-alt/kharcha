const express = require('express');
const mongoose = require('mongoose');
const { createHash } = require('node:crypto');
const Transaction = require('../models/Transaction');
const { withoutPhoto: requireAuth } = require('../middleware/requireAuth');
const requireRole = require('../middleware/requireRole');
const {
  getVersionedList,
  invalidateTransactionLists,
  setVersionedList,
} = require('../utils/transaction_cache');
const asyncHandler = require('../utils/async_handler');
const { encodeCursor, parseTransactionQuery } = require('../utils/transaction_query');
const { validateTransactionBody } = require('../utils/transaction_validation');

const router = express.Router();
router.use(requireAuth, requireRole('user', 'admin'));

function txPayload(tx) {
  return {
    id: tx._id.toString(),
    placeName: tx.placeName,
    area: tx.area,
    category: tx.category,
    amount: tx.amount,
    timeStamp: tx.timeStamp,
    expenseType: tx.expenseType,
    paymentMethod: tx.paymentMethod,
    clientTag: tx.clientTag ?? null,
    date: tx.date.toISOString(),
    latitude: tx.latitude ?? null,
    longitude: tx.longitude ?? null,
  };
}

router.get('/', asyncHandler(async (req, res) => {
  const parsed = parseTransactionQuery(req.query);
  if (parsed.error) return res.status(400).json({ error: parsed.error });

  const { filter: searchFilter, limit, skip, cursor, search } = parsed;
  const cacheQuery = {
    limit,
    skip: cursor ? 0 : skip,
    after: req.query.after ?? null,
    q: search,
  };
  const cached = await getVersionedList(req.user.id, cacheQuery);
  if (cached.value) return res.json(cached.value);

  const filter = { userId: req.user._id, ...searchFilter };
  if (cursor) {
    filter.$and = [
      searchFilter.$or ? { $or: searchFilter.$or } : {},
      {
        $or: [
          { date: { $lt: cursor.date } },
          { date: cursor.date, _id: { $lt: cursor.id } },
        ],
      },
    ].filter((condition) => Object.keys(condition).length > 0);
    delete filter.$or;
  }

  const [rows, total] = await Promise.all([
    Transaction.find(filter)
      .sort({ date: -1, _id: -1 })
      .skip(cursor ? 0 : skip)
      .limit(limit + 1)
      .lean()
      .maxTimeMS(10_000),
    cursor || skip > 0
      ? null
      : Transaction.countDocuments({ userId: req.user._id, ...searchFilter })
        .maxTimeMS(10_000),
  ]);
  const hasMore = rows.length > limit;
  const transactions = rows.slice(0, limit);
  const result = {
    transactions: transactions.map(txPayload),
    pagination: {
      total,
      limit,
      skip,
      hasMore,
      nextCursor: hasMore && transactions.length > 0
        ? encodeCursor(transactions[transactions.length - 1])
        : null,
    },
  };
  void setVersionedList(cached.key, result);
  return res.json(result);
}));

router.post('/', asyncHandler(async (req, res) => {
  const error = validateTransactionBody(req.body);
  if (error) return res.status(400).json({ error });

  const data = {
    userId: req.user._id,
    placeName: req.body.placeName,
    area: req.body.area ?? '',
    category: req.body.category,
    amount: req.body.amount,
    timeStamp: req.body.timeStamp,
    expenseType: req.body.expenseType,
    paymentMethod: req.body.paymentMethod,
    clientTag: req.body.clientTag ?? null,
    date: new Date(req.body.date),
    latitude: req.body.latitude ?? null,
    longitude: req.body.longitude ?? null,
  };
  const idempotencyKey = req.get('Idempotency-Key');
  let replayed = false;
  if (idempotencyKey !== undefined &&
      (typeof idempotencyKey !== 'string' ||
        !/^[A-Za-z0-9._:-]{8,128}$/.test(idempotencyKey))) {
    return res.status(400).json({ error: 'Idempotency-Key is invalid.' });
  }
  if (idempotencyKey) {
    const idempotencyHash = createHash('sha256').update(JSON.stringify({
      placeName: data.placeName,
      area: data.area,
      category: data.category,
      amount: data.amount,
      timeStamp: data.timeStamp,
      expenseType: data.expenseType,
      paymentMethod: data.paymentMethod,
      clientTag: data.clientTag,
      date: data.date,
      latitude: data.latitude,
      longitude: data.longitude,
    })).digest('hex');
    try {
      data.idempotencyKey = idempotencyKey;
      data.idempotencyHash = idempotencyHash;
      data.tx = await Transaction.create(data);
    } catch (error) {
      if (error.code !== 11000) throw error;
      const existing = await Transaction.findOne({
        userId: req.user._id,
        idempotencyKey,
      }).select('+idempotencyHash');
      if (!existing) throw error;
      if (existing.idempotencyHash !== idempotencyHash) {
        return res.status(409).json({
          error: 'This idempotency key was already used for another transaction.',
        });
      }
      data.tx = existing;
      replayed = true;
    }
  } else {
    data.tx = await Transaction.create(data);
  }

  if (!replayed) await invalidateTransactionLists(req.user.id);
  return res.status(replayed ? 200 : 201).json({ transaction: txPayload(data.tx) });
}));

router.put('/:id', asyncHandler(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ error: 'Invalid transaction id.' });
  }
  const error = validateTransactionBody(req.body);
  if (error) return res.status(400).json({ error });

  const tx = await Transaction.findOne({ _id: req.params.id, userId: req.user._id });
  if (!tx) return res.status(404).json({ error: 'Transaction not found.' });

  tx.placeName = req.body.placeName;
  tx.area = req.body.area ?? '';
  tx.category = req.body.category;
  tx.amount = req.body.amount;
  tx.timeStamp = req.body.timeStamp;
  tx.expenseType = req.body.expenseType;
  tx.paymentMethod = req.body.paymentMethod;
  tx.clientTag = req.body.clientTag ?? null;
  tx.date = new Date(req.body.date);
  tx.latitude = req.body.latitude ?? null;
  tx.longitude = req.body.longitude ?? null;
  await tx.save();
  await invalidateTransactionLists(req.user.id);

  return res.json({ transaction: txPayload(tx) });
}));

router.delete('/:id', asyncHandler(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ error: 'Invalid transaction id.' });
  }
  const result = await Transaction.deleteOne({ _id: req.params.id, userId: req.user._id });
  if (result.deletedCount === 0) {
    return res.status(404).json({ error: 'Transaction not found.' });
  }
  await invalidateTransactionLists(req.user.id);
  return res.json({ success: true });
}));

// Bulk delete - backs Profile's "Delete all data".
router.delete('/', asyncHandler(async (req, res) => {
  await Transaction.deleteMany({ userId: req.user._id });
  await invalidateTransactionLists(req.user.id);
  return res.json({ success: true });
}));

module.exports = router;
