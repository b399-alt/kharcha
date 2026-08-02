const mongoose = require('mongoose');

const userSchema = new mongoose.Schema({
  name: { type: String, required: true, trim: true },
  email: { type: String, required: true, unique: true, lowercase: true, trim: true },
  passwordHash: { type: String, required: true },
  monthlyBudget: { type: Number, default: 0, min: 0 },
  // What % of monthlyBudget triggers the "approaching your budget" alert
  // (Dashboard banner + push notification) - 100% ("exceeded") always
  // alerts separately regardless of this.
  alertThresholdPercent: { type: Number, default: 80, min: 1, max: 100 },
  // A small, client-compressed image encoded as a data URI - no separate
  // file storage/CDN set up for this app, so it just lives on the user
  // document. Capped server-side (see PUT /photo) to keep documents small.
  photoBase64: { type: String, default: null },
  createdAt: { type: Date, default: Date.now },
});

module.exports = mongoose.model('User', userSchema);
