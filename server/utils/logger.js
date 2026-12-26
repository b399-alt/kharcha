const { randomUUID } = require('node:crypto');
const pino = require('pino');
const pinoHttp = require('pino-http');

const logger = pino({
  level: process.env.LOG_LEVEL || 'info',
  base: { service: 'kharcha-api' },
  redact: {
    paths: [
      'req.headers.authorization',
      'req.headers.cookie',
      'req.body.password',
      'req.body.currentPassword',
      'req.body.newPassword',
      'req.body.refreshToken',
      'req.body.photoBase64',
    ],
    censor: '[REDACTED]',
  },
});

const requestLogger = pinoHttp({
  logger,
  genReqId(req) {
    const supplied = req.headers['x-request-id'];
    return typeof supplied === 'string' &&
        /^[A-Za-z0-9._-]{1,80}$/.test(supplied)
      ? supplied
      : randomUUID();
  },
  customLogLevel(_req, res, error) {
    if (error || res.statusCode >= 500) return 'error';
    if (res.statusCode >= 400) return 'warn';
    return 'info';
  },
  serializers: {
    req(req) {
      return {
        id: req.id,
        method: req.method,
        path: req.url.split('?')[0],
      };
    },
    res(res) {
      return { statusCode: res.statusCode };
    },
    err(error) {
      return { type: error.name };
    },
  },
});

module.exports = { logger, requestLogger };
