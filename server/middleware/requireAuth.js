const jwt = require('jsonwebtoken');
const User = require('../models/User');
const Session = require('../models/Session');

function requireAuth(req, res, next) {
  Promise.resolve().then(async () => {
    const authHeader = req.headers.authorization ?? '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null;
    if (!token) return res.status(401).json({ error: 'Missing token.' });

    let decoded;
    try {
      decoded = jwt.verify(token, process.env.JWT_SECRET, {
        issuer: 'kharcha-api',
        audience: 'kharcha-mobile',
        algorithms: ['HS256'],
      });
    } catch {
      return res.status(401).json({ error: 'Invalid or expired token.' });
    }

    if (typeof decoded.sub !== 'string' || typeof decoded.sid !== 'string') {
      return res.status(401).json({ error: 'Invalid or expired token.' });
    }

    const session = await Session.findOne({
      _id: decoded.sid,
      userId: decoded.sub,
      expiresAt: { $gt: new Date() },
    });
    if (!session) return res.status(401).json({ error: 'Session expired or revoked.' });

    const user = await User.findById(decoded.sub);
    if (!user) return res.status(401).json({ error: 'User no longer exists.' });

    req.user = user;
    req.session = session;
    return next();
  }).catch(next);
}

module.exports = requireAuth;
