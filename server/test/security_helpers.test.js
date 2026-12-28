const assert = require('node:assert/strict');
const test = require('node:test');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const mongoose = require('mongoose');

const {
  hashPassword,
  validPassword,
  verifyPassword,
  verifyUnknownUserPassword,
} = require('../utils/passwords');
const {
  TOKEN_AUDIENCE,
  TOKEN_ISSUER,
  createAccessToken,
  createRefreshToken,
  hashRefreshToken,
  refreshTokenExpiry,
} = require('../utils/session_tokens');
const requireRole = require('../middleware/requireRole');
const { passwordResetEmail, verificationEmail } = require('../utils/email_templates');
const { validPhoto } = require('../utils/photo_validation');
const { encodeCursor, parseTransactionQuery } = require('../utils/transaction_query');
const { validateTransactionBody } = require('../utils/transaction_validation');

process.env.JWT_SECRET = 'test-secret-with-more-than-thirty-two-characters';

test('refresh tokens are random opaque values and only their hash is persisted', () => {
  const first = createRefreshToken();
  const second = createRefreshToken();

  assert.equal(first.length, 43);
  assert.notEqual(first, second);
  assert.match(hashRefreshToken(first), /^[a-f0-9]{64}$/);
  assert.notEqual(hashRefreshToken(first), first);
  assert.equal(hashRefreshToken(first), hashRefreshToken(first));
});

test('access tokens are scoped to a session and expire after fifteen minutes', () => {
  const token = createAccessToken('user-id', 'session-id');
  const claims = jwt.verify(token, process.env.JWT_SECRET, {
    issuer: TOKEN_ISSUER,
    audience: TOKEN_AUDIENCE,
  });

  assert.equal(claims.sub, 'user-id');
  assert.equal(claims.sid, 'session-id');
  assert.equal(claims.exp - claims.iat, 15 * 60);
});

test('a failed role check logs the role but not the user id or URL', (t) => {
  const consoleLog = t.mock.method(console, 'log', () => {});
  const entries = [];
  let status;
  const res = {
    status(code) { status = code; return this; },
    json() { return this; },
  };
  requireRole('user', 'admin')({
    method: 'GET',
    originalUrl: '/api/transactions?q=private-search',
    user: { id: 'private-user-id', role: 'guest' },
    log: { warn: (...args) => entries.push(args) },
  }, res, () => assert.fail('next must not be called'));

  assert.equal(status, 403);
  assert.equal(consoleLog.mock.callCount(), 0);
  assert.deepEqual(entries, [
    [{ role: 'guest', allowedRoles: ['user', 'admin'] }, 'Role check failed.'],
  ]);
});

test('refresh session expiry is thirty days from issuance', () => {
  const issuedAt = new Date('2026-01-01T00:00:00.000Z');
  assert.equal(
    refreshTokenExpiry(issuedAt).toISOString(),
    '2026-01-31T00:00:00.000Z',
  );
});

const validTransaction = {
  placeName: 'Cafe',
  area: 'Kathmandu',
  category: 'food',
  amount: 125,
  timeStamp: '11:20 AM',
  expenseType: 'personal',
  paymentMethod: 'cash',
  clientTag: null,
  date: '2026-01-01T05:30:00.000Z',
  latitude: 27.7,
  longitude: 85.3,
};

test('transaction validation accepts a valid owner-scoped expense payload', () => {
  assert.equal(validateTransactionBody(validTransaction), null);
  assert.equal(
    validateTransactionBody({ ...validTransaction, expenseType: 'family' }),
    null,
  );
});

test('transaction validation rejects mass assignment and malformed location data', () => {
  assert.match(
    validateTransactionBody({ ...validTransaction, userId: 'another-user' }),
    /unsupported fields/,
  );
  assert.match(
    validateTransactionBody({ ...validTransaction, latitude: 91 }),
    /out of range/,
  );
  assert.match(
    validateTransactionBody({ ...validTransaction, longitude: null }),
    /both be provided/,
  );
});

test('transaction validation rejects invalid types, amounts, and dates', () => {
  assert.match(
    validateTransactionBody({ ...validTransaction, expenseType: 'admin' }),
    /required or invalid/,
  );
  assert.match(
    validateTransactionBody({ ...validTransaction, amount: 0 }),
    /positive finite/,
  );
  assert.match(
    validateTransactionBody({ ...validTransaction, date: 'not-a-date' }),
    /ISO date/,
  );
});

test('password hashes use Argon2id and legacy bcrypt hashes verify for migration', async () => {
  const password = 'a-long-password-for-this-test-123';
  const argonHash = await hashPassword(password);
  const bcryptHash = await bcrypt.hash(password, 4);

  assert.match(argonHash, /^\$argon2id\$/);
  assert.equal(await verifyPassword(password, argonHash), true);
  assert.equal(await verifyPassword('not-the-password', argonHash), false);
  assert.equal(await verifyPassword(password, bcryptHash), true);
  assert.equal(await verifyPassword(`${password}x`, bcryptHash), false);
  assert.equal(await verifyUnknownUserPassword(password), false);
  assert.equal(validPassword('12345678901'), false);
  assert.equal(validPassword('a'.repeat(256)), true);
  assert.equal(validPassword('a'.repeat(257)), false);
});

test('profile photos must match the declared image type signature', () => {
  const pngSignature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const webpSignature = Buffer.from('RIFF0000WEBP');
  const jpegSignature = Buffer.from([0xff, 0xd8, 0xff]);

  assert.equal(validPhoto(null), true);
  assert.equal(validPhoto(`data:image/png;base64,${pngSignature.toString('base64')}`), true);
  assert.equal(validPhoto(`data:image/webp;base64,${webpSignature.toString('base64')}`), true);
  assert.equal(validPhoto(`data:image/jpeg;base64,${jpegSignature.toString('base64')}`), true);
  assert.equal(validPhoto('data:image/webp;base64,SGVsbG8='), false);
  assert.equal(validPhoto('data:image/png;base64,not-base64'), false);
});

test('transaction query rejects operator injection and escapes literal search text', () => {
  assert.match(
    parseTransactionQuery({ '$where': 'return true' }).error,
    /Unsupported/,
  );
  assert.match(parseTransactionQuery({ limit: ['1', '2'] }).error, /limit/);

  const parsed = parseTransactionQuery({ q: '.*', limit: '10' });
  assert.equal(parsed.error, undefined);
  assert.equal(parsed.filter.$or[0].placeName.test('literal .* text'), true);
  assert.equal(parsed.filter.$or[0].placeName.test('arbitrary text'), false);
});

test('transaction cursors preserve the date and document id sort boundary', () => {
  const transaction = {
    date: new Date('2026-01-10T12:30:00.000Z'),
    _id: new mongoose.Types.ObjectId(),
  };
  const parsed = parseTransactionQuery({ after: encodeCursor(transaction) });

  assert.equal(parsed.error, undefined);
  assert.equal(parsed.cursor.date.toISOString(), transaction.date.toISOString());
  assert.equal(parsed.cursor.id.toString(), transaction._id.toString());
  assert.match(parseTransactionQuery({ after: 'not-a-cursor' }).error, /cursor/);
});

test('email webhook URL validation enforces HTTPS without credentials in production', () => {
  const { validateWebhookUrl } = require('../utils/email_delivery');
  const previousNodeEnv = process.env.NODE_ENV;
  process.env.NODE_ENV = 'production';
  try {
    assert.equal(
      validateWebhookUrl('https://mailer.example.org/v1/send'),
      'https://mailer.example.org/v1/send',
    );
    assert.throws(
      () => validateWebhookUrl('http://mailer.example.org/v1/send'),
      /HTTPS/,
    );
    assert.throws(
      () => validateWebhookUrl('https://user:pass@mailer.example.org/v1/send'),
      /HTTPS/,
    );
  } finally {
    if (previousNodeEnv === undefined) {
      delete process.env.NODE_ENV;
    } else {
      process.env.NODE_ENV = previousNodeEnv;
    }
  }
});

test('Brevo adapter formats API v3 request and takes precedence over generic webhook', () => {
  const { buildEmailRequest, providerConfigured } = require('../utils/email_delivery');
  const saved = {
    NODE_ENV: process.env.NODE_ENV,
    BREVO_API_KEY: process.env.BREVO_API_KEY,
    EMAIL_FROM: process.env.EMAIL_FROM,
    EMAIL_FROM_NAME: process.env.EMAIL_FROM_NAME,
    EMAIL_WEBHOOK_URL: process.env.EMAIL_WEBHOOK_URL,
    EMAIL_WEBHOOK_TOKEN: process.env.EMAIL_WEBHOOK_TOKEN,
  };
  try {
    process.env.NODE_ENV = 'production';
    process.env.BREVO_API_KEY = 'xkeysib-test-only';
    process.env.EMAIL_FROM = 'noreply@example.org';
    process.env.EMAIL_FROM_NAME = 'Kharcha';
    process.env.EMAIL_WEBHOOK_URL = 'https://webhook.example.org/send';
    process.env.EMAIL_WEBHOOK_TOKEN = 'unused-token';

    assert.equal(providerConfigured(), true);
    const request = buildEmailRequest({
      to: 'user@example.org',
      subject: 'Verify email',
      text: 'Plain text',
      html: '<p>HTML text</p>',
    });
    assert.equal(request.provider, 'brevo');
    assert.equal(request.url, 'https://api.brevo.com/v3/smtp/email');
    assert.equal(request.headers['api-key'], 'xkeysib-test-only');
    assert.equal(request.headers.Authorization, undefined);
    assert.deepEqual(JSON.parse(request.body), {
      sender: { name: 'Kharcha', email: 'noreply@example.org' },
      to: [{ email: 'user@example.org' }],
      subject: 'Verify email',
      textContent: 'Plain text',
      htmlContent: '<p>HTML text</p>',
    });

    delete process.env.BREVO_API_KEY;
    delete process.env.EMAIL_FROM;
    const webhookRequest = buildEmailRequest({
      to: 'user@example.org',
      subject: 'Reset',
      text: 'Plain',
      html: '<p>HTML</p>',
    });
    assert.equal(webhookRequest.provider, 'webhook');
    assert.equal(webhookRequest.url, 'https://webhook.example.org/send');
    assert.equal(webhookRequest.headers.Authorization, 'Bearer unused-token');
  } finally {
    for (const [key, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});

test('account emails carry the link safely in both HTML and plain text', () => {
  const url = 'https://api.example.test/api/auth/verify-email?token=abc&x="><b>';
  for (const build of [verificationEmail, passwordResetEmail]) {
    const { subject, html, text } = build(url);
    assert.match(subject, /Kharcha/);
    assert.ok(text.includes(url));
    assert.ok(html.includes('href="https://api.example.test/api/auth/verify-email?token=abc&amp;x=&quot;&gt;&lt;b&gt;"'));
    assert.ok(!html.includes('<b>'));
  }
});
