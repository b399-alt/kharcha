function requireRole(...roles) {
  return (req, res, next) => {

    if (!req.user || !roles.includes(req.user.role)) {
    console.log('403:', req.method, req.originalUrl, 'allowed:', roles, 'got:', req.user?.role, 'id:', req.user?.id);
      return res.status(403).json({ error: 'You are not allowed to perform this action.' });
    }
    return next();
  };
}

module.exports = requireRole;
