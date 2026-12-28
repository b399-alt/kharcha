const express = require('express');

const Session = require('../models/Session');
const Transaction = require('../models/Transaction');
const User = require('../models/User');
const requireAuth = require('../middleware/requireAuth');
const {
  MAX_PASSWORD_BYTES,
  hashPassword,
  validPassword,
  verifyPassword,
  verifyUnknownUserPassword,
} = require('../utils/passwords');
const { validPhoto } = require('../utils/photo_validation');
const {
  createAccessToken,
  createRefreshToken,
  hashRefreshToken,
  refreshTokenExpiry,
} = require('../utils/session_tokens');
const asyncHandler = require('../utils/async_handler');
const { logger } = require('../utils/logger');
const { invalidateTransactionLists } = require('../utils/transaction_cache');
const {
  createEmailToken,
  hashEmailToken,
  providerConfigured,
  sendEmail,
} = require('../utils/email_delivery');

const router = express.Router();
const GENERIC_SIGNUP_MESSAGE =
  'If this address can be registered, sign in with the password you entered.';

// Deliberately simple RFC-5322-ish check (something@something.tld) rather
// than a full spec-compliant regex - good enough to reject typos/garbage
// without rejecting real addresses.
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

// Two parts of the app can refresh with the same token at the same moment.
const REFRESH_RACE_MS = 30 * 1000;

// Sends without holding up the response: how long it takes, or whether it
// fails, would otherwise reveal that the address has an account.
function sendEmailInBackground(message) {
  sendEmail(message).catch((error) => {
    logger.error({ errorType: error.name }, 'Account email was not sent.');
  });
}

async function createSession(user) {
  const refreshToken = createRefreshToken();
  const session = await Session.create({
    userId: user._id,
    refreshTokenHash: hashRefreshToken(refreshToken),
    expiresAt: refreshTokenExpiry(),
  });
  const accessToken = createAccessToken(user._id, session._id);
  return { token: accessToken, accessToken, refreshToken };
}

function userPayload(user) {
  return {
    id: user._id.toString(),
    name: user.name,
    email: user.email,
    monthlyBudget: user.monthlyBudget,
    alertThresholdPercent: user.alertThresholdPercent,
    alertWhenExceeded: user.alertWhenExceeded,
    minDwellMinutes: user.minDwellMinutes,
    photoBase64: user.photoBase64 ?? null,
    emailVerified: user.emailVerified !== false,
    createdAt: user.createdAt.toISOString(),
  };
}

router.post('/signup', asyncHandler(async (req, res) => {
  const { name, email, password, monthlyBudget, photoBase64 } = req.body ?? {};
  if (typeof name !== 'string' || typeof email !== 'string' ||
      typeof password !== 'string') {
    return res.status(400).json({ error: 'name, email, and password are required.' });
  }
  if (name.trim().length < 1 || name.trim().length > 80) {
    return res.status(400).json({ error: 'Name must be between 1 and 80 characters.' });
  }
  if (!validPassword(password)) {
    return res.status(400).json({
      error: `Password must be at least 12 characters and no more than ${MAX_PASSWORD_BYTES} UTF-8 bytes.`,
    });
  }
  if (email.length > 254) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }
  if (!validPhoto(photoBase64)) {
    return res.status(400).json({ error: 'Photo must be a small JPEG, PNG, or WebP image.' });
  }

  const normalizedEmail = email.toLowerCase().trim();
  if (!EMAIL_PATTERN.test(normalizedEmail)) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }
  const budget = monthlyBudget === undefined ? 0 : monthlyBudget;
  if (typeof budget !== 'number' || !Number.isFinite(budget) ||
      budget < 0 || budget > 1_000_000_000_000) {
    return res.status(400).json({ error: 'Monthly budget must be a positive number.' });
  }

  const passwordHash = await hashPassword(password);
  const existing = await User.findOne({ email: normalizedEmail });
  if (existing) {
    return res.status(202).json({ message: GENERIC_SIGNUP_MESSAGE });
  }

  if (process.env.NODE_ENV === 'production' && !providerConfigured()) {
    return res.status(503).json({
      error: 'Email verification is temporarily unavailable. Try again later.',
    });
  }

  const verificationToken = createEmailToken();
  let createdUser = null;
  try {
    createdUser = await User.create({
      name: name.trim(),
      email: normalizedEmail,
      passwordHash,
      monthlyBudget: budget,
      photoBase64: photoBase64 ?? null,
      emailVerified: false,
      emailVerificationTokenHash: hashEmailToken(verificationToken),
      emailVerificationExpiresAt: new Date(Date.now() + 24 * 60 * 60 * 1000),
    });
    const verifyUrl = `${process.env.EMAIL_VERIFY_URL ||
      `${process.env.KHARCHA_PUBLIC_API_URL || ''}/api/auth/verify-email`}?token=${encodeURIComponent(verificationToken)}`;
    await sendEmail({
      to: normalizedEmail,
      subject: 'Verify your Kharcha account',
      text: `Verify your Kharcha account: ${verifyUrl}`,
      html: `<p>Verify your Kharcha account:</p><p><a href="${verifyUrl}">Verify email</a></p>`,
    });
  } catch (error) {
    if (createdUser && error.statusCode) {
      await User.deleteOne({ _id: createdUser._id });
    }
    // A concurrent signup can win the unique-email race; preserve the same
    // non-enumerating response rather than leaking a duplicate-key error.
    if (error.code !== 11000) throw error;
  }

  // Never reveal whether the address was new. Registration does not create
  // a session; the user signs in through the same flow as an existing user.
  return res.status(202).json({ message: GENERIC_SIGNUP_MESSAGE });
}));

router.post('/login', asyncHandler(async (req, res) => {
  const { email, password } = req.body ?? {};
  if (typeof email !== 'string' || typeof password !== 'string' ||
      email.length > 254 || Buffer.byteLength(password, 'utf8') > MAX_PASSWORD_BYTES) {
    return res.status(400).json({ error: 'email and password are required.' });
  }

  const normalizedEmail = email.toLowerCase().trim();
  const user = await User.findOne({ email: normalizedEmail });
  if (!user) {
    await verifyUnknownUserPassword(password);
    return res.status(401).json({ error: 'Invalid email or password.' });
  }

  const matches = await verifyPassword(password, user.passwordHash);
  if (!matches) {
    return res.status(401).json({ error: 'Invalid email or password.' });
  }
  // New accounts are explicitly unverified. Existing accounts created before
  // this field was introduced remain compatible; they have no false value.
  if (user.emailVerified === false) {
    return res.status(403).json({
      error: 'Verify your email address before signing in.',
    });
  }
  if (user.passwordHash.startsWith('$2')) {
    user.passwordHash = await hashPassword(password);
    await user.save();
  }

  return res.json({ ...await createSession(user), user: userPayload(user) });
}));

router.get('/verify-email', asyncHandler(async (req, res) => {
  const token = req.query?.token;
  if (typeof token !== 'string' || token.length < 20 || token.length > 128) {
    return res.status(400).send('Invalid or expired verification link.');
  }

  const user = await User.findOne({
    emailVerificationTokenHash: hashEmailToken(token),
    emailVerificationExpiresAt: { $gt: new Date() },
  }).select('+emailVerificationTokenHash');
  if (!user) {
    return res.status(400).send('Invalid or expired verification link.');
  }

  user.emailVerified = true;
  user.emailVerifiedAt = new Date();
  user.emailVerificationTokenHash = null;
  user.emailVerificationExpiresAt = null;
  await user.save();
  return res.send(
    '<html><body><h1>Email verified</h1><p>You can now sign in to Kharcha.</p></body></html>',
  );
}));

router.post('/resend-verification', asyncHandler(async (req, res) => {
  const email = req.body?.email;
  if (typeof email !== 'string' || email.length > 254) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }
  const normalizedEmail = email.toLowerCase().trim();
  if (!EMAIL_PATTERN.test(normalizedEmail)) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }

  const user = await User.findOne({ email: normalizedEmail })
    .select('+emailVerificationTokenHash');
  if (user && user.emailVerified === false) {
    const token = createEmailToken();
    user.emailVerificationTokenHash = hashEmailToken(token);
    user.emailVerificationExpiresAt = new Date(Date.now() + 24 * 60 * 60 * 1000);
    await user.save();
    const verifyUrl = `${process.env.EMAIL_VERIFY_URL ||
      `${process.env.KHARCHA_PUBLIC_API_URL || ''}/api/auth/verify-email`}?token=${encodeURIComponent(token)}`;
    sendEmailInBackground({
      to: normalizedEmail,
      subject: 'Verify your Kharcha account',
      text: `Verify your Kharcha account: ${verifyUrl}`,
      html: `<p>Verify your Kharcha account:</p><p><a href="${verifyUrl}">Verify email</a></p>`,
    });
  }

  return res.status(202).json({
    message: 'If an unverified account exists, a verification link has been sent.',
  });
}));

router.post('/forgot-password', asyncHandler(async (req, res) => {
  const email = req.body?.email;
  if (typeof email !== 'string' || email.length > 254) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }
  const normalizedEmail = email.toLowerCase().trim();
  if (!EMAIL_PATTERN.test(normalizedEmail)) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }

  const user = await User.findOne({ email: normalizedEmail })
    .select('+passwordResetTokenHash');
  if (user) {
    const token = createEmailToken();
    user.passwordResetTokenHash = hashEmailToken(token);
    user.passwordResetExpiresAt = new Date(Date.now() + 60 * 60 * 1000);
    await user.save();
    const resetUrl = `${process.env.EMAIL_RESET_URL ||
      `${process.env.KHARCHA_PUBLIC_API_URL || ''}/api/auth/reset-password`}?token=${encodeURIComponent(token)}`;
    sendEmailInBackground({
      to: normalizedEmail,
      subject: 'Reset your Kharcha password',
      text: `Reset your Kharcha password: ${resetUrl}`,
      html: `<p>Reset your Kharcha password:</p><p><a href="${resetUrl}">Reset password</a></p>`,
    });
  }

  return res.status(202).json({
    message: 'If an account exists for this address, password-reset instructions have been sent.',
  });
}));

router.get('/reset-password', asyncHandler(async (req, res) => {
  const token = req.query?.token;
  if (typeof token !== 'string' || token.length < 20 || token.length > 128) {
    return res.status(400).send('Invalid or expired reset link.');
  }
  const user = await User.findOne({
    passwordResetTokenHash: hashEmailToken(token),
    passwordResetExpiresAt: { $gt: new Date() },
  }).select('+passwordResetTokenHash');
  if (!user) {
    return res.status(400).send('Invalid or expired reset link.');
  }

  const escapedToken = token.replaceAll('&', '&amp;').replaceAll('"', '&quot;');
  return res.type('html').send(`<!doctype html><html><body>
    <h1>Reset your Kharcha password</h1>
    <form method="post" action="/api/auth/reset-password">
      <input type="hidden" name="token" value="${escapedToken}">
      <label>New password <input type="password" name="newPassword" minlength="12" required></label>
      <button type="submit">Reset password</button>
    </form>
  </body></html>`);
}));

router.post('/reset-password', asyncHandler(async (req, res) => {
  const token = req.body?.token;
  const newPassword = req.body?.newPassword;
  if (typeof token !== 'string' || token.length < 20 || token.length > 128) {
    return res.status(400).json({ error: 'Invalid or expired reset link.' });
  }
  if (!validPassword(newPassword)) {
    return res.status(400).json({
      error: `Password must be at least 12 characters and no more than ${MAX_PASSWORD_BYTES} UTF-8 bytes.`,
    });
  }

  const user = await User.findOne({
    passwordResetTokenHash: hashEmailToken(token),
    passwordResetExpiresAt: { $gt: new Date() },
  }).select('+passwordResetTokenHash');
  if (!user) {
    return res.status(400).json({ error: 'Invalid or expired reset link.' });
  }

  user.passwordHash = await hashPassword(newPassword);
  user.passwordResetTokenHash = null;
  user.passwordResetExpiresAt = null;
  await user.save();
  await Session.deleteMany({ userId: user._id });
  if (req.is('application/x-www-form-urlencoded')) {
    return res.type('html').send(
      '<html><body><h1>Password updated</h1><p>You can now sign in to Kharcha.</p></body></html>',
    );
  }
  return res.json({ success: true });
}));

router.post('/refresh', asyncHandler(async (req, res) => {
  const refreshToken = req.body?.refreshToken;
  if (typeof refreshToken !== 'string' || refreshToken.length < 40 ||
      refreshToken.length > 128) {
    return res.status(401).json({ error: 'Invalid or expired refresh token.' });
  }

  const tokenHash = hashRefreshToken(refreshToken);
  const now = new Date();
  const session = await Session.findOne({
    refreshTokenHash: tokenHash,
    expiresAt: { $gt: now },
  }).select('+refreshTokenHash');

  if (!session) {
    // Reuse of an old token suggests theft, so it ends the session. A token
    // replaced moments ago is far more likely two requests racing: refuse
    // it, but leave the session to whichever request won.
    const reused = await Session.findOne({
      usedRefreshTokenHashes: tokenHash,
    }).select('+usedRefreshTokenHashes');
    const justReplaced = reused &&
      reused.usedRefreshTokenHashes.at(-1) === tokenHash &&
      now - reused.lastUsedAt < REFRESH_RACE_MS;
    if (reused && !justReplaced) await Session.deleteOne({ _id: reused._id });
    return res.status(401).json({ error: 'Invalid or expired refresh token.' });
  }

  const nextRefreshToken = createRefreshToken();
  const rotated = await Session.findOneAndUpdate(
    {
      _id: session._id,
      refreshTokenHash: tokenHash,
      expiresAt: { $gt: now },
    },
    {
      $set: {
        refreshTokenHash: hashRefreshToken(nextRefreshToken),
        expiresAt: refreshTokenExpiry(now),
        lastUsedAt: now,
      },
      $push: {
        usedRefreshTokenHashes: {
          $each: [tokenHash],
          $slice: -128,
        },
      },
    },
    { new: true },
  );

  if (!rotated) {
    // Another request replaced this token a moment ago.
    return res.status(401).json({ error: 'Invalid or expired refresh token.' });
  }

  const accessToken = createAccessToken(session.userId, session._id);
  return res.json({
    token: accessToken,
    accessToken,
    refreshToken: nextRefreshToken,
  });
}));

router.post('/logout', asyncHandler(async (req, res) => {
  const refreshToken = req.body?.refreshToken;
  if (typeof refreshToken === 'string' && refreshToken.length <= 128) {
    await Session.deleteOne({ refreshTokenHash: hashRefreshToken(refreshToken) });
  }
  return res.json({ success: true });
}));

router.post('/logout-all', requireAuth, asyncHandler(async (req, res) => {
  await Session.deleteMany({ userId: req.user._id });
  return res.json({ success: true });
}));

router.delete('/account', requireAuth, asyncHandler(async (req, res) => {
  const currentPassword = req.body?.currentPassword;
  if (typeof currentPassword !== 'string' || currentPassword.length === 0 ||
      Buffer.byteLength(currentPassword, 'utf8') > MAX_PASSWORD_BYTES) {
    return res.status(400).json({ error: 'Current password is required.' });
  }

  if (!await verifyPassword(currentPassword, req.user.passwordHash)) {
    return res.status(401).json({ error: 'Current password is incorrect.' });
  }

  const userId = req.user._id;
  // End sessions first so no other device can add data during the deletion.
  await Session.deleteMany({ userId });
  await Transaction.deleteMany({ userId });
  await invalidateTransactionLists(userId.toString());
  await User.deleteOne({ _id: userId });
  return res.json({ success: true });
}));

router.get('/me', requireAuth, asyncHandler(async (req, res) => {
  return res.json({ user: userPayload(req.user) });
}));

router.put('/budget', requireAuth, asyncHandler(async (req, res) => {
  const budget = req.body?.monthlyBudget;
  if (typeof budget !== 'number' || !Number.isFinite(budget) ||
      budget < 0 || budget > 1_000_000_000_000) {
    return res.status(400).json({ error: 'Monthly budget must be a positive number.' });
  }

  // Budget Setup's single Save button also covers these two tracking
  // preferences that live on the same screen - both optional so other
  // callers of this endpoint (e.g. onboarding) can keep sending just the
  // budget.
  const { alertWhenExceeded, minDwellMinutes } = req.body ?? {};
  if (alertWhenExceeded !== undefined && typeof alertWhenExceeded !== 'boolean') {
    return res.status(400).json({ error: 'alertWhenExceeded must be a boolean.' });
  }
  if (minDwellMinutes !== undefined && ![2, 5, 10].includes(Number(minDwellMinutes))) {
    return res.status(400).json({ error: 'minDwellMinutes must be 2, 5, or 10.' });
  }

  req.user.monthlyBudget = budget;
  if (alertWhenExceeded !== undefined) req.user.alertWhenExceeded = alertWhenExceeded;
  if (minDwellMinutes !== undefined) req.user.minDwellMinutes = Number(minDwellMinutes);
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
}));

router.put('/alert-threshold', requireAuth, asyncHandler(async (req, res) => {
  const percent = req.body?.alertThresholdPercent;
  if (typeof percent !== 'number' || !Number.isInteger(percent) ||
      percent < 1 || percent > 100) {
    return res.status(400).json({ error: 'Alert threshold must be between 1 and 100.' });
  }

  req.user.alertThresholdPercent = percent;
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
}));

router.put('/profile', requireAuth, asyncHandler(async (req, res) => {
  const name = req.body?.name;
  if (typeof name !== 'string' || !name.trim() || name.trim().length > 80) {
    return res.status(400).json({ error: 'Name must be between 1 and 80 characters.' });
  }

  req.user.name = name.trim();
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
}));

router.put('/password', requireAuth, asyncHandler(async (req, res) => {
  const { currentPassword, newPassword } = req.body ?? {};
  if (typeof currentPassword !== 'string' || currentPassword.length === 0) {
    return res.status(400).json({ error: 'Current and new password are required.' });
  }
  if (Buffer.byteLength(currentPassword, 'utf8') > MAX_PASSWORD_BYTES) {
    return res.status(400).json({ error: 'Current password is invalid.' });
  }
  if (!validPassword(newPassword)) {
    return res.status(400).json({
      error: `New password must be at least 12 characters and no more than ${MAX_PASSWORD_BYTES} UTF-8 bytes.`,
    });
  }

  const matches = await verifyPassword(currentPassword, req.user.passwordHash);
  if (!matches) {
    return res.status(401).json({ error: 'Current password is incorrect.' });
  }

  req.user.passwordHash = await hashPassword(newPassword);
  await req.user.save();

  await Session.deleteMany({ userId: req.user._id });
  return res.json({
    ...await createSession(req.user),
    user: userPayload(req.user),
  });
}));

router.put('/photo', requireAuth, asyncHandler(async (req, res) => {
  const photoBase64 = req.body?.photoBase64;
  if (!validPhoto(photoBase64)) {
    return res.status(400).json({
      error: 'Photo must be a small JPEG, PNG, or WebP image, or null.',
    });
  }

  req.user.photoBase64 = photoBase64 ?? null;
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
}));

module.exports = router;
