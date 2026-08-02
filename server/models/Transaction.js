const mongoose = require('mongoose');

const transactionSchema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  placeName: { type: String, required: true, trim: true },
  area: { type: String, default: '', trim: true },
  category: { type: String, required: true, trim: true },
  amount: { type: Number, required: true, min: 0 },
  timeStamp: { type: String, required: true },
  expenseType: { type: String, required: true }, // personal, work, official, business
  paymentMethod: { type: String, required: true }, // cash, digital
  clientTag: { type: String, default: null },
  date: { type: Date, required: true },
  latitude: { type: Number, default: null },
  longitude: { type: Number, default: null },
  createdAt: { type: Date, default: Date.now },
});

module.exports = mongoose.model('Transaction', transactionSchema);
