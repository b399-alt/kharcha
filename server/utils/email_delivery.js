const { randomBytes, createHash } = require('node:crypto');
const { logger } = require('./logger');

function createEmailToken() {
  return randomBytes(32).toString('base64url');
}

function hashEmailToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

function providerConfigured() {
  return Boolean(process.env.EMAIL_WEBHOOK_URL);
}

function validateWebhookUrl(rawUrl) {
  const parsed = new URL(rawUrl);
  const allowedProtocols = process.env.NODE_ENV === 'production'
    ? ['https:']
    : ['http:', 'https:'];
  if (!allowedProtocols.includes(parsed.protocol) ||
      parsed.username || parsed.password) {
    const error = new Error(
      'EMAIL_WEBHOOK_URL must be a valid HTTPS URL without embedded credentials in production.',
    );
    error.statusCode = 503;
    throw error;
  }
  return parsed.toString();
}

async function sendEmail({ to, subject, text, html }) {
  const rawUrl = process.env.EMAIL_WEBHOOK_URL;
  if (!rawUrl) {
    if (process.env.NODE_ENV === 'production') {
      const error = new Error('Email delivery is not configured.');
      error.statusCode = 503;
      throw error;
    }
    return { delivered: false };
  }

  const url = validateWebhookUrl(rawUrl);
  let response;
  try {
    response = await fetch(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(process.env.EMAIL_WEBHOOK_TOKEN
          ? { Authorization: `Bearer ${process.env.EMAIL_WEBHOOK_TOKEN}` }
          : {}),
      },
      body: JSON.stringify({ to, subject, text, html }),
      signal: AbortSignal.timeout(10_000),
    });
  } catch (cause) {
    logger.warn({ errorType: cause.name ?? 'Error' }, 'Email webhook request failed.');
    const error = new Error('Email delivery failed.');
    error.statusCode = 503;
    throw error;
  }

  if (!response.ok) {
    logger.warn({ statusCode: response.status }, 'Email webhook rejected request.');
    const error = new Error('Email delivery failed.');
    error.statusCode = 503;
    throw error;
  }
  return { delivered: true };
}

module.exports = {
  createEmailToken,
  hashEmailToken,
  providerConfigured,
  sendEmail,
  validateWebhookUrl,
};
