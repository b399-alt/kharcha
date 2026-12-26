const argon2 = require('argon2');
const bcrypt = require('bcryptjs');
const { randomBytes } = require('node:crypto');

const ARGON2_OPTIONS = {
  type: argon2.argon2id,
  memoryCost: 19_456,
  timeCost: 2,
  parallelism: 1,
};
const MAX_PASSWORD_BYTES = 256;
const dummyHashPromise = argon2.hash(randomBytes(32), ARGON2_OPTIONS);

function validPassword(password) {
  return typeof password === 'string' &&
    password.length >= 12 &&
    Buffer.byteLength(password, 'utf8') <= MAX_PASSWORD_BYTES;
}

async function hashPassword(password) {
  return argon2.hash(password, ARGON2_OPTIONS);
}

async function verifyPassword(password, passwordHash) {
  if (passwordHash.startsWith('$argon2id$')) {
    return argon2.verify(passwordHash, password);
  }
  if (passwordHash.startsWith('$2') &&
      Buffer.byteLength(password, 'utf8') <= 72) {
    return bcrypt.compare(password, passwordHash);
  }
  return false;
}

async function verifyUnknownUserPassword(password) {
  return argon2.verify(await dummyHashPromise, password);
}

module.exports = {
  MAX_PASSWORD_BYTES,
  hashPassword,
  validPassword,
  verifyPassword,
  verifyUnknownUserPassword,
};
