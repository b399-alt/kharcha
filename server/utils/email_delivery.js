const { randomBytes, createHash } = require('node:crypto');
const { logger } = require('./logger');

const DEFAULT_BREVO_API_URL = 'https://api.brevo.com/v3/smtp/email';
const SIMPLE_EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function createEmailToken() {
  return randomBytes(32).toString('base64url');
}

function hashEmailToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

function isBrevoConfigured() {
  return Boolean(process.env.BREVO_API_KEY && process.env.EMAIL_FROM);
}

function providerConfigured() {
  return isBrevoConfigured() || Boolean(process.env.EMAIL_WEBHOOK_URL);
}

function validateWebhookUrl(rawUrl, envName = 'EMAIL_WEBHOOK_URL') {
  const parsed = new URL(rawUrl);
  const allowedProtocols = process.env.NODE_ENV === 'production'
    ? ['https:']
    : ['http:', 'https:'];
  if (!allowedProtocols.includes(parsed.protocol) ||
      parsed.username || parsed.password) {
    const error = new Error(
      `${envName} must be a valid HTTPS URL without embedded credentials in production.`,
    );
    error.statusCode = 503;
    throw error;
  }
  return parsed.toString();
}

function buildEmailRequest({ to, subject, text, html }) {
  if (isBrevoConfigured()) {
    const senderEmail = process.env.EMAIL_FROM.trim();
    if (!SIMPLE_EMAIL_PATTERN.test(senderEmail)) {
      const error = new Error('EMAIL_FROM must be a valid email address.');
      error.statusCode = 503;
      throw error;
    }
    const url = validateWebhookUrl(
      process.env.BREVO_API_URL || DEFAULT_BREVO_API_URL,
      'BREVO_API_URL',
    );
    const senderName = (process.env.EMAIL_FROM_NAME || 'Kharcha').trim() || 'Kharcha';
    return {
      provider: 'brevo',
      url,
      headers: {
        Accept: 'application/json',
        'Content-Type': 'application/json',
        'api-key': process.env.BREVO_API_KEY,
      },
      body: JSON.stringify({
        sender: { name: senderName, email: senderEmail },
        to: [{ email: to }],
        subject,
        ...(text ? { textContent: text } : {}),
        ...(html ? { htmlContent: html } : {}),
      }),
    };
  }

  const rawUrl = process.env.EMAIL_WEBHOOK_URL;
  if (!rawUrl) return null;

  return {
    provider: 'webhook',
    url: validateWebhookUrl(rawUrl),
    headers: {
      'Content-Type': 'application/json',
      ...(process.env.EMAIL_WEBHOOK_TOKEN
        ? { Authorization: `Bearer ${process.env.EMAIL_WEBHOOK_TOKEN}` }
        : {}),
    },
    body: JSON.stringify({ to, subject, text, html }),
  };
}

async function sendEmail({ to, subject, text, html }) {
  const request = buildEmailRequest({ to, subject, text, html });
  if (!request) {
    if (process.env.NODE_ENV === 'production') {
      const error = new Error('Email delivery is not configured.');
      error.statusCode = 503;
      throw error;
    }
    return { delivered: false };
  }

  let response;
  try {
    response = await fetch(request.url, {
      method: 'POST',
      headers: request.headers,
      body: request.body,
      signal: AbortSignal.timeout(10_000),
    });
  } catch (cause) {
    logger.warn(
      { provider: request.provider, errorType: cause.name ?? 'Error' },
      'Email provider request failed.',
    );
    const error = new Error('Email delivery failed.');
    error.statusCode = 503;
    throw error;
  }

  if (!response.ok) {
    logger.warn(
      { provider: request.provider, statusCode: response.status },
      'Email provider rejected request.',
    );
    const error = new Error('Email delivery failed.');
    error.statusCode = 503;
    throw error;
  }
  return { delivered: true };
}

module.exports = {
  buildEmailRequest,
  createEmailToken,
  hashEmailToken,
  isBrevoConfigured,
  providerConfigured,
  sendEmail,
  validateWebhookUrl,
};
