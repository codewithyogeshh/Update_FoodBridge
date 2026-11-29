import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// Cryptographic password hashing utility using SHA-256 with unique salts.
/// Ensures plain-text passwords are never stored in persistent storage.
class PasswordHasher {
  PasswordHasher._();

  static final Random _secureRandom = Random.secure();

  /// Generates a random 16-byte hex salt string.
  static String generateSalt([int length = 16]) {
    final values = List<int>.generate(length, (_) => _secureRandom.nextInt(256));
    return values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Hashes a plain password with a salt using SHA-256.
  /// Returns in the format: `salt:hash`.
  static String hashPassword(String plainPassword, {String? salt}) {
    final effectiveSalt = salt ?? generateSalt();
    final combined = '$effectiveSalt:$plainPassword';
    final bytes = utf8.encode(combined);
    final digest = sha256.convert(bytes);
    return '$effectiveSalt:$digest';
  }

  /// Verifies a plain password against a stored string.
  /// Supports both `salt:hash` format and direct comparison for legacy entries.
  static bool verifyPassword(String plainPassword, String stored) {
    if (stored.contains(':')) {
      final parts = stored.split(':');
      if (parts.length == 2) {
        final salt = parts[0];
        final expectedHash = parts[1];
        final combined = '$salt:$plainPassword';
        final computedDigest = sha256.convert(utf8.encode(combined)).toString();
        return computedDigest == expectedHash;
      }
    }
    // Backward compatibility fallback for legacy plain passwords
    return plainPassword == stored;
  }

  /// Checks if stored password string is already hashed.
  static bool isHashed(String stored) {
    if (!stored.contains(':')) return false;
    final parts = stored.split(':');
    return parts.length == 2 && parts[1].length == 64; // SHA-256 hex is 64 chars
  }
}
