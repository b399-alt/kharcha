const mongoose = require('mongoose');

const userSchema = new mongoose.Schema({
  name: { type: String, required: true, trim: true },
  email: { type: String, required: true, unique: true, lowercase: true, trim: true },
  passwordHash: { type: String, required: true },
  role: { type: String, enum: ['user', 'admin'], default: 'user', immutable: true },
  monthlyBudget: { type: Number, default: 0, min: 0 },
  // What % of monthlyBudget triggers the "approaching your budget" alert
  // (Dashboard banner + push notification) - 100% ("exceeded") alerts
  // separately, gated by alertWhenExceeded below instead of this.
  alertThresholdPercent: { type: Number, default: 80, min: 1, max: 100 },
  // Whether the separate "budget exceeded" (100%) push notification fires
  // at all - independent of alertThresholdPercent, which only controls
  // the earlier "approaching your budget" warning.
  alertWhenExceeded: { type: Boolean, default: true },
  // Minutes a geofence exit must be dwelled at before GeofenceManager
  // treats it as a real visit worth prompting for (vs. just passing
  // through) - see GeofenceManager's dwell-detection.
  minDwellMinutes: { type: Number, default: 5, enum: [2, 5, 10] },
  // A small, client-compressed image encoded as a data URI - no separate
  // file storage/CDN set up for this app, so it just lives on the user
  // document. Capped server-side (see PUT /photo) to keep documents small.
  photoBase64: { type: String, default: null },
  emailVerified: { type: Boolean, default: null },
  emailVerifiedAt: { type: Date, default: null },
  emailVerificationTokenHash: { type: String, default: null, select: false },
  emailVerificationExpiresAt: { type: Date, default: null, select: false },
  passwordResetTokenHash: { type: String, default: null, select: false },
  passwordResetExpiresAt: { type: Date, default: null, select: false },
  createdAt: { type: Date, default: Date.now },
});

// Emailed links are looked up by token hash; most accounts have none.
for (const field of ['emailVerificationTokenHash', 'passwordResetTokenHash']) {
  userSchema.index(
    { [field]: 1 },
    { partialFilterExpression: { [field]: { $type: 'string' } } },
  );
}

module.exports = mongoose.model('User', userSchema);
