const { createHash, randomBytes } = require('node:crypto');
const jwt = require('jsonwebtoken');

const ACCESS_TOKEN_TTL = '15m';
const REFRESH_TOKEN_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const TOKEN_ISSUER = 'kharcha-api';
const TOKEN_AUDIENCE = 'kharcha-mobile';

function hashRefreshToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

function createRefreshToken() {
  return randomBytes(32).toString('base64url');
}

function createAccessToken(userId, sessionId) {
  return jwt.sign(
    { sub: userId.toString(), sid: sessionId.toString() },
    process.env.JWT_SECRET,
    {
      expiresIn: ACCESS_TOKEN_TTL,
      issuer: TOKEN_ISSUER,
      audience: TOKEN_AUDIENCE,
    },
  );
}

function refreshTokenExpiry(from = new Date()) {
  return new Date(from.getTime() + REFRESH_TOKEN_TTL_MS);
}

module.exports = {
  ACCESS_TOKEN_TTL,
  TOKEN_AUDIENCE,
  TOKEN_ISSUER,
  createAccessToken,
  createRefreshToken,
  hashRefreshToken,
  refreshTokenExpiry,
};
