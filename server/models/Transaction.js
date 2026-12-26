const mongoose = require('mongoose');

const transactionSchema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  placeName: { type: String, required: true, trim: true },
  area: { type: String, default: '', trim: true },
  category: { type: String, required: true, trim: true },
  amount: { type: Number, required: true, min: 0.0000001 },
  timeStamp: { type: String, required: true },
  expenseType: {
    type: String,
    required: true,
    enum: ['personal', 'work', 'official', 'business', 'family'],
  },
  paymentMethod: {
    type: String,
    required: true,
    enum: ['cash', 'digital', 'esewa', 'khalti', 'bank_transfer', 'debit_card',
      'credit_card', 'other'],
  },
  clientTag: { type: String, default: null },
  idempotencyKey: { type: String, default: undefined, select: false },
  idempotencyHash: { type: String, default: undefined, select: false },
  date: { type: Date, required: true },
  latitude: { type: Number, default: null },
  longitude: { type: Number, default: null },
  createdAt: { type: Date, default: Date.now },
});

transactionSchema.index({ userId: 1, date: -1, _id: -1 });
transactionSchema.index(
  { userId: 1, idempotencyKey: 1 },
  { unique: true, partialFilterExpression: { idempotencyKey: { $type: 'string' } } },
);

module.exports = mongoose.model('Transaction', transactionSchema);
