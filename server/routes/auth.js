const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const User = require('../models/User');

const router = express.Router();

// Deliberately simple RFC-5322-ish check (something@something.tld) rather
// than a full spec-compliant regex - good enough to reject typos/garbage
// without rejecting real addresses.
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function signToken(user) {
  return jwt.sign(
    { sub: user._id.toString() },
    process.env.JWT_SECRET,
    { expiresIn: '90d' },
  );
}

function userPayload(user) {
  return {
    id: user._id.toString(),
    name: user.name,
    email: user.email,
    monthlyBudget: user.monthlyBudget,
    photoBase64: user.photoBase64 ?? null,
    createdAt: user.createdAt.toISOString(),
  };
}

router.post('/signup', async (req, res) => {
  const { name, email, password, monthlyBudget } = req.body ?? {};
  if (!name || !email || !password) {
    return res.status(400).json({ error: 'name, email, and password are required.' });
  }
  if (password.length < 6) {
    return res.status(400).json({ error: 'Password must be at least 6 characters.' });
  }

  const normalizedEmail = String(email).toLowerCase().trim();
  if (!EMAIL_PATTERN.test(normalizedEmail)) {
    return res.status(400).json({ error: 'Enter a valid email address.' });
  }

  const budget = Number(monthlyBudget);
  if (monthlyBudget !== undefined && (!Number.isFinite(budget) || budget < 0)) {
    return res.status(400).json({ error: 'Monthly budget must be a positive number.' });
  }

  const existing = await User.findOne({ email: normalizedEmail });
  if (existing) {
    return res.status(409).json({ error: 'An account with this email already exists.' });
  }

  const passwordHash = await bcrypt.hash(password, 10);
  const user = await User.create({
    name: name.trim(),
    email: normalizedEmail,
    passwordHash,
    monthlyBudget: Number.isFinite(budget) && budget > 0 ? budget : 0,
  });

  return res.status(201).json({ token: signToken(user), user: userPayload(user) });
});

router.post('/login', async (req, res) => {
  const { email, password } = req.body ?? {};
  if (!email || !password) {
    return res.status(400).json({ error: 'email and password are required.' });
  }

  const normalizedEmail = String(email).toLowerCase().trim();
  const user = await User.findOne({ email: normalizedEmail });
  if (!user) {
    return res.status(401).json({ error: 'Invalid email or password.' });
  }

  const matches = await bcrypt.compare(password, user.passwordHash);
  if (!matches) {
    return res.status(401).json({ error: 'Invalid email or password.' });
  }

  return res.json({ token: signToken(user), user: userPayload(user) });
});

async function requireAuth(req, res, next) {
  const authHeader = req.headers.authorization ?? '';
  const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'Missing token.' });

  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
    const user = await User.findById(decoded.sub);
    if (!user) return res.status(401).json({ error: 'User no longer exists.' });
    req.user = user;
    return next();
  } catch {
    return res.status(401).json({ error: 'Invalid or expired token.' });
  }
}

router.get('/me', requireAuth, async (req, res) => {
  return res.json({ user: userPayload(req.user) });
});

router.put('/budget', requireAuth, async (req, res) => {
  const budget = Number(req.body?.monthlyBudget);
  if (!Number.isFinite(budget) || budget < 0) {
    return res.status(400).json({ error: 'Monthly budget must be a positive number.' });
  }

  req.user.monthlyBudget = budget;
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
});

router.put('/profile', requireAuth, async (req, res) => {
  const name = req.body?.name;
  if (!name || !String(name).trim()) {
    return res.status(400).json({ error: 'Name cannot be empty.' });
  }

  req.user.name = String(name).trim();
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
});

router.put('/password', requireAuth, async (req, res) => {
  const { currentPassword, newPassword } = req.body ?? {};
  if (!currentPassword || !newPassword) {
    return res.status(400).json({ error: 'Current and new password are required.' });
  }
  if (newPassword.length < 6) {
    return res.status(400).json({ error: 'New password must be at least 6 characters.' });
  }

  const matches = await bcrypt.compare(currentPassword, req.user.passwordHash);
  if (!matches) {
    return res.status(401).json({ error: 'Current password is incorrect.' });
  }

  req.user.passwordHash = await bcrypt.hash(newPassword, 10);
  await req.user.save();

  return res.json({ success: true });
});

router.put('/photo', requireAuth, async (req, res) => {
  const photoBase64 = req.body?.photoBase64;
  if (photoBase64 !== null && typeof photoBase64 !== 'string') {
    return res.status(400).json({ error: 'photoBase64 must be a string or null.' });
  }
  // The client is expected to compress before sending (see
  // AuthController.updatePhoto) - this is a hard backstop, not the primary
  // size control, so a generous 1.5mb (well under express.json's 2mb
  // request-body cap) is fine here.
  if (photoBase64 && photoBase64.length > 1_500_000) {
    return res.status(400).json({ error: 'Photo is too large. Try a smaller image.' });
  }

  req.user.photoBase64 = photoBase64 ?? null;
  await req.user.save();

  return res.json({ user: userPayload(req.user) });
});

module.exports = router;
