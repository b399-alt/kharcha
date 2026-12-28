function requireRole(...roles) {
  return (req, res, next) => {
    if (!req.user || !roles.includes(req.user.role)) {
      req.log?.warn({ role: req.user?.role, allowedRoles: roles }, 'Role check failed.');
      return res.status(403).json({ error: 'You are not allowed to perform this action.' });
    }
    return next();
  };
}

module.exports = requireRole;
