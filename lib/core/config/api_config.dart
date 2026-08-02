/// The deployed Kharcha backend (server/), shared by every service that
/// talks to it - auth, budget/profile, and transactions.
class ApiConfig {
  ApiConfig._();

  static const baseUrl = 'https://kharcha-3dlf.onrender.com';
}
