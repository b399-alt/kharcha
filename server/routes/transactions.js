const express = require('express');
const Transaction = require('../models/Transaction');
const requireAuth = require('../middleware/requireAuth');

const router = express.Router();
router.use(requireAuth);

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

function validateBody(body) {
  const { placeName, category, amount, timeStamp, expenseType, paymentMethod, date } =
    body ?? {};
  if (!placeName || !category || !timeStamp || !expenseType || !paymentMethod || !date) {
    return 'placeName, category, timeStamp, expenseType, paymentMethod, and date are required.';
  }
  if (typeof amount !== 'number' || !Number.isFinite(amount) || amount < 0) {
    return 'amount must be a positive number.';
  }
  if (isNaN(new Date(date).getTime())) {
    return 'date must be a valid date.';
  }
  return null;
}

router.get('/', async (req, res) => {
  const transactions = await Transaction.find({ userId: req.user._id }).sort({ date: -1 });
  return res.json({ transactions: transactions.map(txPayload) });
});

router.post('/', async (req, res) => {
  const error = validateBody(req.body);
  if (error) return res.status(400).json({ error });

  const tx = await Transaction.create({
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
  });

  return res.status(201).json({ transaction: txPayload(tx) });
});

router.put('/:id', async (req, res) => {
  const error = validateBody(req.body);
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

  return res.json({ transaction: txPayload(tx) });
});

router.delete('/:id', async (req, res) => {
  const result = await Transaction.deleteOne({ _id: req.params.id, userId: req.user._id });
  if (result.deletedCount === 0) {
    return res.status(404).json({ error: 'Transaction not found.' });
  }
  return res.json({ success: true });
});

// Bulk delete - backs Profile's "Delete all data".
router.delete('/', async (req, res) => {
  await Transaction.deleteMany({ userId: req.user._id });
  return res.json({ success: true });
});

module.exports = router;
