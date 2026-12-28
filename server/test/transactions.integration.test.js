process.env.JWT_SECRET = 'integration-test-secret-with-at-least-32-chars';
process.env.TRUST_PROXY_HOPS = '0';
process.env.LOG_LEVEL = 'silent';
delete process.env.REDIS_URL;

const assert = require('node:assert/strict');
const test = require('node:test');
const bcrypt = require('bcryptjs');
const mongoose = require('mongoose');
const supertest = require('supertest');
const { MongoMemoryServer } = require('mongodb-memory-server');
const { createApp } = require('../app');
const { hashPassword } = require('../utils/passwords');
const {
  createEmailToken,
  hashEmailToken,
} = require('../utils/email_delivery');
const Session = require('../models/Session');
const Transaction = require('../models/Transaction');
const User = require('../models/User');
const { createAccessToken } = require('../utils/session_tokens');

test('transaction API pages, searches, compresses, and enforces owner/idempotency boundaries', {
  timeout: 180_000,
}, async (t) => {
  const mongo = await MongoMemoryServer.create();
  await mongoose.connect(mongo.getUri());
  t.after(async () => {
    await mongoose.disconnect();
    await mongo.stop();
  });

  const firstUser = await User.create({
    name: 'First user',
    email: 'first@example.test',
    passwordHash: 'unused-test-hash',
  });
  const secondUser = await User.create({
    name: 'Second user',
    email: 'second@example.test',
    passwordHash: 'unused-test-hash',
  });
  const legacyPassword = 'legacy-password-used-for-integration';
  const legacyUser = await User.create({
    name: 'Legacy user',
    email: 'legacy@example.test',
    passwordHash: await bcrypt.hash(legacyPassword, 4),
  });
  const verificationToken = createEmailToken();
  const unverifiedUser = await User.create({
    name: 'Unverified user',
    email: 'unverified@example.test',
    passwordHash: await hashPassword('unverified-password-123'),
    emailVerified: false,
    emailVerificationTokenHash: hashEmailToken(verificationToken),
    emailVerificationExpiresAt: new Date(Date.now() + 60_000),
  });

  async function tokenFor(user) {
    const session = await Session.create({
      userId: user._id,
      refreshTokenHash: `${user._id.toString().padEnd(64, 'a')}`,
      expiresAt: new Date(Date.now() + 60_000),
    });
    return createAccessToken(user._id, session._id);
  }

  const firstToken = await tokenFor(firstUser);
  const secondToken = await tokenFor(secondUser);
  const api = supertest(createApp());
  const health = await api.get('/health').expect(200);
  assert.deepEqual(health.body, {
    status: 'ok',
    database: 'connected',
    redis: 'disabled',
  });
  await api.get('/privacy-policy').expect(200);
  await api.get('/delete-account').expect(200);
  await api
    .post('/api/auth/login')
    .send({ email: legacyUser.email, password: legacyPassword })
    .expect(200);
  const migratedLegacyUser = await User.findById(legacyUser._id);
  assert.match(migratedLegacyUser.passwordHash, /^\$argon2id\$/);
  await api
    .post('/api/auth/login')
    .send({ email: unverifiedUser.email, password: 'unverified-password-123' })
    .expect(403);
  await api
    .get(`/api/auth/verify-email?token=${encodeURIComponent(verificationToken)}`)
    .expect(200)
    .expect(/Your email is verified/);
  // Mail apps and browsers may load the link twice.
  await api
    .get(`/api/auth/verify-email?token=${encodeURIComponent(verificationToken)}`)
    .expect(200)
    .expect(/Your email is verified/);
  await api
    .get(`/api/auth/verify-email?token=${createEmailToken()}`)
    .expect(400)
    .expect('Content-Type', /html/)
    .expect(/This link no longer works/);
  await api
    .post('/api/auth/login')
    .send({ email: unverifiedUser.email, password: 'unverified-password-123' })
    .expect(200);
  const formToken = createEmailToken();
  await User.updateOne({ _id: unverifiedUser._id }, {
    passwordResetTokenHash: hashEmailToken(formToken),
    passwordResetExpiresAt: new Date(Date.now() + 60_000),
  });
  const resetForm = (newPassword) => api
    .post('/api/auth/reset-password')
    .type('form')
    .send({ token: formToken, newPassword });
  await api.get(`/api/auth/reset-password?token=${formToken}`)
    .expect(200)
    .expect(new RegExp(`value="${formToken}"`));
  await resetForm('short').expect(400).expect(/That password is too short/);
  await resetForm('form-reset-password-123').expect(200).expect(/Your password is changed/);
  await resetForm('form-reset-password-456').expect(400).expect(/This link no longer works/);

  const resetToken = createEmailToken();
  unverifiedUser.passwordResetTokenHash = hashEmailToken(resetToken);
  unverifiedUser.passwordResetExpiresAt = new Date(Date.now() + 60_000);
  await unverifiedUser.save();
  await api
    .post('/api/auth/reset-password')
    .send({ token: resetToken, newPassword: 'new-reset-password-123' })
    .expect(200);
  await api
    .post('/api/auth/login')
    .send({ email: unverifiedUser.email, password: 'new-reset-password-123' })
    .expect(200);

  // Two requests racing with one refresh token: one wins, neither ends the
  // session. The same old token turning up later does end it.
  const login = await api
    .post('/api/auth/login')
    .send({ email: unverifiedUser.email, password: 'new-reset-password-123' })
    .expect(200);
  const oldToken = login.body.refreshToken;
  const race = await Promise.all([1, 2].map(() => api
    .post('/api/auth/refresh')
    .send({ refreshToken: oldToken })));
  assert.deepEqual(race.map((r) => r.status).sort(), [200, 401]);
  const winner = race.find((r) => r.status === 200).body;
  await api.get('/api/auth/me')
    .set('Authorization', `Bearer ${winner.accessToken}`)
    .expect(200)
    .expect('Cache-Control', 'no-store');
  await Session.updateMany(
    { userId: unverifiedUser._id },
    { $set: { lastUsedAt: new Date(Date.now() - 60_000) } },
  );
  await api.post('/api/auth/refresh').send({ refreshToken: oldToken }).expect(401);
  await api.get('/api/auth/me')
    .set('Authorization', `Bearer ${winner.accessToken}`)
    .expect(401);

  const missing = await api.get('/api/nothing-here').expect(404);
  assert.deepEqual(missing.body, { error: 'Not found.' });
  await api.get('/api/transactions/%E0%A4%A')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(400);
  await api.post('/api/auth/login')
    .send({ email: 'a@example.test', password: 'x'.repeat(40_000) })
    .expect(413);

  const body = {
    placeName: 'Literal .* Market',
    area: 'Kathmandu',
    category: 'shopping',
    amount: 250,
    timeStamp: '10:00 AM',
    expenseType: 'personal',
    paymentMethod: 'cash',
    date: '2026-12-26T14:00:00.000Z',
    latitude: 27.7,
    longitude: 85.3,
  };

  const created = await api
    .post('/api/transactions')
    .set('Authorization', `Bearer ${firstToken}`)
    .set('Idempotency-Key', 'manual-expense-1')
    .send(body)
    .expect(201);
  const repeated = await api
    .post('/api/transactions')
    .set('Authorization', `Bearer ${firstToken}`)
    .set('Idempotency-Key', 'manual-expense-1')
    .send(body)
    .expect(200);

  assert.equal(repeated.body.transaction.id, created.body.transaction.id);
  assert.equal(await Transaction.countDocuments({ userId: firstUser._id }), 1);
  await api
    .post('/api/transactions')
    .set('Authorization', `Bearer ${firstToken}`)
    .set('Idempotency-Key', 'manual-expense-1')
    .send({ ...body, amount: 300 })
    .expect(409);

  for (let index = 0; index < 8; index++) {
    await api
      .post('/api/transactions')
      .set('Authorization', `Bearer ${firstToken}`)
      .send({
        ...body,
        placeName: `Expense ${index} ${'x'.repeat(110)}`,
        date: new Date(Date.UTC(2026, 11, 26, 13, index)).toISOString(),
      })
      .expect(201);
  }

  const compressed = await api
    .get('/api/transactions?limit=100')
    .set('Authorization', `Bearer ${firstToken}`)
    .set('Accept-Encoding', 'br')
    .expect(200);
  assert.equal(compressed.headers['content-encoding'], 'br');

  const firstPage = await api
    .get('/api/transactions?limit=3')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.equal(firstPage.body.transactions.length, 3);
  assert.equal(firstPage.body.pagination.total, 9);
  assert.equal(firstPage.body.pagination.hasMore, true);

  const nextPage = await api
    .get(`/api/transactions?limit=3&after=${encodeURIComponent(firstPage.body.pagination.nextCursor)}`)
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.equal(nextPage.body.transactions.length, 3);
  assert.equal(
    firstPage.body.transactions.some(
      (item) => nextPage.body.transactions.some((next) => next.id === item.id),
    ),
    false,
  );

  const literalSearch = await api
    .get('/api/transactions?q=%2E%2A')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.deepEqual(
    literalSearch.body.transactions.map((item) => item.placeName),
    ['Literal .* Market'],
  );
  await api
    .get('/api/transactions?%24where=true')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(400);
  await api
    .put(`/api/transactions/${created.body.transaction.id}`)
    .set('Authorization', `Bearer ${secondToken}`)
    .send(body)
    .expect(404);
  const secondUserList = await api
    .get('/api/transactions')
    .set('Authorization', `Bearer ${secondToken}`)
    .expect(200);
  assert.equal(secondUserList.body.transactions.length, 0);
  await api
    .delete(`/api/transactions/${created.body.transaction.id}`)
    .set('Authorization', `Bearer ${secondToken}`)
    .expect(404);
  await api
    .delete('/api/transactions')
    .set('Authorization', `Bearer ${secondToken}`)
    .expect(200);
  assert.equal(await Transaction.countDocuments({ userId: firstUser._id }), 9);

  const originalFetch = global.fetch;
  let geocodingRequests = 0;
  global.fetch = async (url, options) => {
    geocodingRequests++;
    const lookup = new URL(url);
    assert.match(options.headers['User-Agent'], /^Kharcha\//);
    if (lookup.pathname === '/api/') {
      assert.equal(lookup.searchParams.get('q'), 'Nanglo, Nepal');
      assert.equal(lookup.searchParams.get('lang'), 'en');
      return new Response(JSON.stringify({
        features: [{
          properties: {
            name: 'Nanglo Bakery',
            suburb: 'Thamel',
            city: 'Kathmandu',
          },
        }],
      }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    }

    assert.equal(lookup.pathname, '/reverse');
    assert.equal(lookup.searchParams.get('lat'), '27.7');
    assert.equal(lookup.searchParams.get('lon'), '85.3');
    return new Response(JSON.stringify({
      name: 'Test Cafe',
      category: 'amenity',
      type: 'cafe',
      address: {
        road: 'Test Road',
        neighbourhood: 'Thamel',
        city: 'Kathmandu',
      },
    }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
  };
  t.after(() => {
    global.fetch = originalFetch;
  });

  await api
    .get('/api/geocoding/reverse?lat=91&lng=85.3')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(400);
  const place = await api
    .get('/api/geocoding/reverse?lat=27.7&lng=85.3')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.deepEqual(place.body, {
    placeName: 'Test Cafe',
    area: 'Thamel, Kathmandu',
    category: 'food',
  });
  const cachedPlace = await api
    .get('/api/geocoding/reverse?lat=27.7&lng=85.3')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.deepEqual(cachedPlace.body, place.body);
  assert.equal(geocodingRequests, 1);
  await api
    .get('/api/geocoding/autocomplete?query=N')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(400);
  const suggestions = await api
    .get('/api/geocoding/autocomplete?query=Nanglo')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.deepEqual(suggestions.body, {
    suggestions: [{
      placeName: 'Nanglo Bakery',
      area: 'Thamel',
      placeId: null,
    }],
  });
  const cachedSuggestions = await api
    .get('/api/geocoding/autocomplete?query=nanglo')
    .set('Authorization', `Bearer ${firstToken}`)
    .expect(200);
  assert.deepEqual(cachedSuggestions.body, suggestions.body);
  assert.equal(geocodingRequests, 2);

  const deletionPassword = 'account-delete-password-123';
  const deletionUser = await User.create({
    name: 'Deletion user',
    email: 'deletion@example.test',
    passwordHash: await hashPassword(deletionPassword),
  });
  const deletionToken = await tokenFor(deletionUser);
  await Transaction.create({
    userId: deletionUser._id,
    placeName: 'Private place',
    category: 'other',
    amount: 50,
    timeStamp: '10:00 AM',
    expenseType: 'personal',
    paymentMethod: 'cash',
    date: new Date(),
  });
  await api
    .delete('/api/auth/account')
    .set('Authorization', `Bearer ${deletionToken}`)
    .send({ currentPassword: 'incorrect-password' })
    .expect(401);
  assert.ok(await User.exists({ _id: deletionUser._id }));
  assert.equal(await Transaction.countDocuments({ userId: deletionUser._id }), 1);

  await api
    .delete('/api/auth/account')
    .set('Authorization', `Bearer ${deletionToken}`)
    .send({ currentPassword: deletionPassword })
    .expect(200);
  assert.equal(await User.exists({ _id: deletionUser._id }), null);
  assert.equal(await Session.countDocuments({ userId: deletionUser._id }), 0);
  assert.equal(await Transaction.countDocuments({ userId: deletionUser._id }), 0);
  await api
    .get('/api/transactions')
    .set('Authorization', `Bearer ${deletionToken}`)
    .expect(401);
  assert.ok(await User.exists({ _id: secondUser._id }));

  const previousNodeEnv = process.env.NODE_ENV;
  process.env.NODE_ENV = 'production';
  try {
    const prodApi = supertest(createApp());
    const prodHealth = await prodApi.get('/health').expect(200);
    assert.equal(prodHealth.body.status, 'ok');
    await prodApi.head('/health').expect(200);
    await prodApi.post('/health').expect(426);
    await prodApi.get('/').expect(426);
  } finally {
    if (previousNodeEnv === undefined) {
      delete process.env.NODE_ENV;
    } else {
      process.env.NODE_ENV = previousNodeEnv;
    }
  }

  // Repeated wrong passwords are stopped, but successful sign-ins from a
  // shared address are not.
  const loginLimitApi = supertest(createApp());
  for (let i = 0; i < 10; i += 1) {
    await loginLimitApi
      .post('/api/auth/login')
      .send({ email: legacyUser.email, password: 'wrong-password-123' })
      .expect(401);
  }
  await loginLimitApi
    .post('/api/auth/login')
    .send({ email: legacyUser.email, password: 'wrong-password-123' })
    .expect(429);
  const sharedAddressApi = supertest(createApp());
  for (let i = 0; i < 12; i += 1) {
    await sharedAddressApi
      .post('/api/auth/login')
      .send({ email: legacyUser.email, password: legacyPassword })
      .expect(200);
  }

  const emailRateLimitApi = supertest(createApp());
  for (let i = 0; i < 5; i += 1) {
    await emailRateLimitApi
      .post('/api/auth/forgot-password')
      .send({ email: 'nobody@example.test' })
      .expect(202);
  }
  await emailRateLimitApi
    .post('/api/auth/forgot-password')
    .send({ email: 'nobody@example.test' })
    .expect(429);

  for (let i = 0; i < 5; i += 1) {
    await emailRateLimitApi
      .post('/api/auth/resend-verification')
      .send({ email: 'nobody@example.test' })
      .expect(202);
  }
  await emailRateLimitApi
    .post('/api/auth/resend-verification')
    .send({ email: 'nobody@example.test' })
    .expect(429);
});
