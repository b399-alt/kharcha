const ALLOWED_FIELDS = new Set([
  'placeName', 'area', 'category', 'amount', 'timeStamp', 'expenseType',
  'paymentMethod', 'clientTag', 'date', 'latitude', 'longitude',
]);
const EXPENSE_TYPES = new Set(['personal', 'work', 'official', 'business', 'family']);
const PAYMENT_METHODS = new Set([
  'cash', 'digital', 'esewa', 'khalti', 'bank_transfer', 'debit_card',
  'credit_card', 'other',
]);

function validateTransactionBody(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return 'A transaction object is required.';
  }
  if (Object.keys(body).some((key) => !ALLOWED_FIELDS.has(key))) {
    return 'The transaction contains unsupported fields.';
  }

  const { placeName, category, amount, timeStamp, expenseType, paymentMethod, date } =
    body;
  if (typeof placeName !== 'string' || !placeName.trim() || placeName.length > 120 ||
      typeof category !== 'string' || !category.trim() || category.length > 80 ||
      typeof timeStamp !== 'string' || !timeStamp.trim() || timeStamp.length > 40 ||
      typeof expenseType !== 'string' || !EXPENSE_TYPES.has(expenseType) ||
      typeof paymentMethod !== 'string' || !PAYMENT_METHODS.has(paymentMethod)) {
    return 'placeName, category, timeStamp, expenseType, paymentMethod, and date are required or invalid.';
  }
  if (typeof amount !== 'number' || !Number.isFinite(amount) ||
      amount <= 0 || amount > 1_000_000_000_000) {
    return 'amount must be a positive finite number.';
  }
  if (typeof date !== 'string' ||
      !/^\d{4}-\d{2}-\d{2}T/.test(date) ||
      !Number.isFinite(Date.parse(date))) {
    return 'date must be a valid ISO date.';
  }
  if (body.area !== undefined &&
      (typeof body.area !== 'string' || body.area.length > 160)) {
    return 'area must be a string no longer than 160 characters.';
  }
  if (body.clientTag !== undefined && body.clientTag !== null &&
      (typeof body.clientTag !== 'string' || body.clientTag.length > 120)) {
    return 'clientTag must be a string or null.';
  }

  const { latitude, longitude } = body;
  const hasLatitude = latitude !== undefined && latitude !== null;
  const hasLongitude = longitude !== undefined && longitude !== null;
  if (hasLatitude !== hasLongitude) {
    return 'latitude and longitude must both be provided or both be null.';
  }
  if (hasLatitude &&
      (typeof latitude !== 'number' || !Number.isFinite(latitude) ||
        latitude < -90 || latitude > 90 ||
        typeof longitude !== 'number' || !Number.isFinite(longitude) ||
        longitude < -180 || longitude > 180)) {
    return 'latitude or longitude is out of range.';
  }
  return null;
}

module.exports = { validateTransactionBody };
