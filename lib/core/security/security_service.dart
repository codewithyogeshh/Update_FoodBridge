import 'package:flutter/foundation.dart';

/// Represents the status of a rate limit evaluation.
class RateLimitResult {
  final bool isAllowed;
  final int remainingAttempts;
  final Duration? lockoutRemaining;
  final String? message;

  const RateLimitResult({
    required this.isAllowed,
    required this.remainingAttempts,
    this.lockoutRemaining,
    this.message,
  });

  int get retryAfterSeconds => lockoutRemaining?.inSeconds ?? 0;
  int get retryAfterMinutes => lockoutRemaining != null
      ? (lockoutRemaining!.inSeconds / 60).ceil()
      : 0;
}

class _RateLimitEntry {
  final List<DateTime> attempts = [];
  DateTime? lockedUntil;

  void cleanOld(DateTime now, Duration window) {
    attempts.removeWhere((t) => now.difference(t) > window);
  }
}

/// Centralized security service providing rate limiting, brute-force lockout,
/// and access protection across authentication, OTP checks, and donation actions.
class SecurityService {
  static final SecurityService _instance = SecurityService._internal();
  static SecurityService get instance => _instance;

  SecurityService._internal();

  final Map<String, _RateLimitEntry> _entries = {};

  // Default parameters
  static const int defaultMaxLoginAttempts = 5;
  static const Duration defaultLoginWindow = Duration(minutes: 5);
  static const Duration defaultLoginLockout = Duration(minutes: 15);

  static const int defaultMaxOtpAttempts = 5;
  static const Duration defaultOtpWindow = Duration(minutes: 10);
  static const Duration defaultOtpLockout = Duration(minutes: 15);

  static const int defaultMaxDonationsPerHour = 12;
  static const Duration defaultDonationWindow = Duration(hours: 1);

  /// Evaluate rate limit status without recording an attempt.
  RateLimitResult checkRateLimit(
    String key, {
    int maxAttempts = 5,
    Duration window = const Duration(minutes: 5),
    Duration lockoutDuration = const Duration(minutes: 15),
  }) {
    final now = DateTime.now();
    final entry = _entries[key];
    if (entry == null) {
      return RateLimitResult(
        isAllowed: true,
        remainingAttempts: maxAttempts,
      );
    }

    // Check active lockout
    if (entry.lockedUntil != null && entry.lockedUntil!.isAfter(now)) {
      final remaining = entry.lockedUntil!.difference(now);
      final mins = (remaining.inSeconds / 60).ceil();
      return RateLimitResult(
        isAllowed: false,
        remainingAttempts: 0,
        lockoutRemaining: remaining,
        message: 'खूप जास्त अयशस्वी प्रयत्न! कृपया $mins मिनिटे प्रतीक्षा करा. (Too many attempts. Locked for $mins min).',
      );
    }

    // Clean old expired attempts outside the window
    entry.cleanOld(now, window);

    final remaining = maxAttempts - entry.attempts.length;
    if (remaining <= 0) {
      entry.lockedUntil = now.add(lockoutDuration);
      final mins = (lockoutDuration.inSeconds / 60).ceil();
      return RateLimitResult(
        isAllowed: false,
        remainingAttempts: 0,
        lockoutRemaining: lockoutDuration,
        message: 'प्रयत्नांची मर्यादा ओलांडली. कृपया $mins मिनिटांनी पुन्हा प्रयत्न करा.',
      );
    }

    return RateLimitResult(
      isAllowed: true,
      remainingAttempts: remaining,
    );
  }

  /// Record a failure attempt for a given key.
  RateLimitResult recordFailure(
    String key, {
    int maxAttempts = 5,
    Duration window = const Duration(minutes: 5),
    Duration lockoutDuration = const Duration(minutes: 15),
  }) {
    final now = DateTime.now();
    final entry = _entries.putIfAbsent(key, () => _RateLimitEntry());
    entry.cleanOld(now, window);
    entry.attempts.add(now);

    final remaining = maxAttempts - entry.attempts.length;
    if (remaining <= 0) {
      entry.lockedUntil = now.add(lockoutDuration);
      final mins = (lockoutDuration.inSeconds / 60).ceil();
      return RateLimitResult(
        isAllowed: false,
        remainingAttempts: 0,
        lockoutRemaining: lockoutDuration,
        message: 'खूप चुकीचे प्रयत्न! सुरक्षिततेसाठी हे खाते $mins मिनिटांसाठी लॉक केले आहे. (Too many failed attempts. Locked for $mins min).',
      );
    }

    return RateLimitResult(
      isAllowed: true,
      remainingAttempts: remaining,
      message: 'चुकीचा पासवर्ड/कोड. शिल्लक प्रयत्न: $remaining. (Remaining attempts: $remaining)',
    );
  }

  /// Reset attempts for a key after successful operation.
  void recordSuccess(String key) {
    _entries.remove(key);
  }

  // --- Convenience Helpers ---

  /// Login Rate Limiter (5 attempts / 5 mins -> 15 min lockout)
  RateLimitResult checkLoginRateLimit(String email) {
    final cleanEmail = email.trim().toLowerCase();
    return checkRateLimit(
      'login:$cleanEmail',
      maxAttempts: defaultMaxLoginAttempts,
      window: defaultLoginWindow,
      lockoutDuration: defaultLoginLockout,
    );
  }

  RateLimitResult recordLoginFailure(String email) {
    final cleanEmail = email.trim().toLowerCase();
    return recordFailure(
      'login:$cleanEmail',
      maxAttempts: defaultMaxLoginAttempts,
      window: defaultLoginWindow,
      lockoutDuration: defaultLoginLockout,
    );
  }

  void recordLoginSuccess(String email) {
    final cleanEmail = email.trim().toLowerCase();
    recordSuccess('login:$cleanEmail');
  }

  /// OTP Verification Rate Limiter for Pickup and Delivery
  RateLimitResult checkOtpRateLimit(String donationId, {String action = 'pickup'}) {
    return checkRateLimit(
      'otp:$action:$donationId',
      maxAttempts: defaultMaxOtpAttempts,
      window: defaultOtpWindow,
      lockoutDuration: defaultOtpLockout,
    );
  }

  RateLimitResult recordOtpFailure(String donationId, {String action = 'pickup'}) {
    return recordFailure(
      'otp:$action:$donationId',
      maxAttempts: defaultMaxOtpAttempts,
      window: defaultOtpWindow,
      lockoutDuration: defaultOtpLockout,
    );
  }

  void recordOtpSuccess(String donationId, {String action = 'pickup'}) {
    recordSuccess('otp:$action:$donationId');
  }

  /// Donation creation rate limit (prevent spam/flooding)
  RateLimitResult checkDonationCreationRateLimit(String userId) {
    return checkRateLimit(
      'create_donation:$userId',
      maxAttempts: defaultMaxDonationsPerHour,
      window: defaultDonationWindow,
      lockoutDuration: const Duration(minutes: 30),
    );
  }

  void recordDonationCreation(String userId) {
    recordFailure(
      'create_donation:$userId',
      maxAttempts: defaultMaxDonationsPerHour,
      window: defaultDonationWindow,
      lockoutDuration: const Duration(minutes: 30),
    );
  }

  /// Reset all entries (for testing only)
  @visibleForTesting
  void resetAll() {
    _entries.clear();
  }
}
