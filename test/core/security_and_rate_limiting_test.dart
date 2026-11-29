import 'package:flutter_test/flutter_test.dart';
import 'package:foodbridge/core/router/route_guard.dart';
import 'package:foodbridge/core/security/input_sanitizer.dart';
import 'package:foodbridge/core/security/password_hasher.dart';
import 'package:foodbridge/core/security/security_service.dart';
import 'package:foodbridge/features/authentication/domain/models/app_user.dart';

void main() {
  group('SecurityService Rate Limiting & Lockout Tests', () {
    setUp(() {
      SecurityService.instance.resetAll();
    });

    test('allows operations within limit threshold', () {
      final key = 'test_action';
      for (int i = 0; i < 4; i++) {
        final res = SecurityService.instance.recordFailure(
          key,
          maxAttempts: 5,
          lockoutDuration: const Duration(minutes: 10),
        );
        expect(res.isAllowed, isTrue);
        expect(res.remainingAttempts, 5 - (i + 1));
      }
    });

    test('locks out when maximum attempts are reached', () {
      final email = 'attacker@test.com';
      // 5 failed login attempts
      for (int i = 0; i < 4; i++) {
        final res = SecurityService.instance.recordLoginFailure(email);
        expect(res.isAllowed, isTrue);
      }

      // 5th failed attempt triggers lockout
      final fifth = SecurityService.instance.recordLoginFailure(email);
      expect(fifth.isAllowed, isFalse);
      expect(fifth.remainingAttempts, 0);
      expect(fifth.lockoutRemaining, isNotNull);

      // Subsequent check confirms locked status
      final check = SecurityService.instance.checkLoginRateLimit(email);
      expect(check.isAllowed, isFalse);
    });

    test('clears rate limit counter upon successful operation', () {
      final email = 'user@test.com';
      SecurityService.instance.recordLoginFailure(email);
      SecurityService.instance.recordLoginFailure(email);

      // Record success
      SecurityService.instance.recordLoginSuccess(email);

      final check = SecurityService.instance.checkLoginRateLimit(email);
      expect(check.isAllowed, isTrue);
      expect(check.remainingAttempts, 5);
    });

    test('OTP rate limiter locks out after 5 consecutive failed OTP entries', () {
      final donationId = 'dn-task-404';
      for (int i = 0; i < 5; i++) {
        SecurityService.instance.recordOtpFailure(donationId, action: 'pickup');
      }

      final check = SecurityService.instance.checkOtpRateLimit(donationId, action: 'pickup');
      expect(check.isAllowed, isFalse);
    });
  });

  group('InputSanitizer Security Tests', () {
    test('strips dangerous HTML and script tags from text inputs', () {
      const malicious = 'Fresh Food <script>alert("hacked")</script> <b>Satara</b>';
      final clean = InputSanitizer.sanitizeText(malicious);
      expect(clean, isNot(contains('<script>')));
      expect(clean, isNot(contains('alert')));
      expect(clean, isNot(contains('<b>')));
      expect(clean, contains('Fresh Food'));
      expect(clean, contains('Satara'));
    });

    test('strips SQL comment tokens and javascript URIs', () {
      const input = 'Rice donation -- drop table donations; javascript:alert(1)';
      final clean = InputSanitizer.sanitizeText(input);
      expect(clean, isNot(contains('--')));
      expect(clean, isNot(contains('javascript:')));
      expect(clean, contains('Rice donation'));
    });

    test('enforces max length on text fields', () {
      final longText = 'A' * 200;
      final truncated = InputSanitizer.sanitizeText(longText, maxLength: 50);
      expect(truncated.length, 50);
    });

    test('validates email formats strictly', () {
      expect(InputSanitizer.isValidEmail('donor@foodbridge.org'), isTrue);
      expect(InputSanitizer.isValidEmail('invalid-email'), isFalse);
      expect(InputSanitizer.isValidEmail(''), isFalse);
      expect(InputSanitizer.isValidEmail(null), isFalse);
    });

    test('validates 10-digit Indian mobile numbers', () {
      expect(InputSanitizer.isValidPhone('9876543210'), isTrue);
      expect(InputSanitizer.isValidPhone('+91 9876543210'), isTrue);
      expect(InputSanitizer.isValidPhone('12345'), isFalse);
      expect(InputSanitizer.isValidPhone('4876543210'), isFalse); // Starts with 4
    });

    test('validates strong password rules', () {
      expect(InputSanitizer.isStrongPassword('FoodBridge@2026'), isTrue);
      expect(InputSanitizer.isStrongPassword('weak'), isFalse); // Too short
      expect(InputSanitizer.isStrongPassword('alllowercase123!'), isFalse); // No uppercase
      expect(InputSanitizer.isStrongPassword('ALLUPPERCASE123!'), isFalse); // No lowercase
      expect(InputSanitizer.isStrongPassword('NoSpecialChar123'), isFalse); // No special char
    });
  });

  group('PasswordHasher Cryptographic Security Tests', () {
    test('produces salted SHA-256 hash in salt:hash format', () {
      final hash = PasswordHasher.hashPassword('SecretPassword123!');
      expect(hash.contains(':'), isTrue);
      final parts = hash.split(':');
      expect(parts.length, 2);
      expect(parts[0].length, 32); // 16 bytes hex salt
      expect(parts[1].length, 64); // SHA-256 hex digest
    });

    test('verifies correct password against generated hash', () {
      const password = 'MySecurePassword@2026';
      final hash = PasswordHasher.hashPassword(password);
      expect(PasswordHasher.verifyPassword(password, hash), isTrue);
      expect(PasswordHasher.verifyPassword('WrongPassword', hash), isFalse);
    });

    test('supports backward compatibility with legacy plain text entries', () {
      expect(PasswordHasher.verifyPassword('legacy123', 'legacy123'), isTrue);
      expect(PasswordHasher.verifyPassword('wrong', 'legacy123'), isFalse);
    });
  });

  group('RouteGuard Unauthorized Access & RBAC Tests', () {
    test('unauthenticated users are redirected to /login on private routes', () {
      expect(
        RouteGuard.evaluate(
          location: '/donor',
          isAuthenticated: false,
          userRole: null,
        ),
        equals('/login'),
      );

      expect(
        RouteGuard.evaluate(
          location: '/admin/dashboard',
          isAuthenticated: false,
          userRole: null,
        ),
        equals('/login'),
      );
    });

    test('authenticated users on /login are redirected to their role home', () {
      expect(
        RouteGuard.evaluate(
          location: '/login',
          isAuthenticated: true,
          userRole: UserRole.volunteer,
        ),
        equals('/volunteer'),
      );

      expect(
        RouteGuard.evaluate(
          location: '/onboarding',
          isAuthenticated: true,
          userRole: UserRole.ngo,
        ),
        equals('/ngo'),
      );
    });

    test('non-admin users cannot access /admin routes', () {
      expect(
        RouteGuard.evaluate(
          location: '/admin',
          isAuthenticated: true,
          userRole: UserRole.donor,
        ),
        equals('/donor'),
      );

      expect(
        RouteGuard.evaluate(
          location: '/admin/settings',
          isAuthenticated: true,
          userRole: UserRole.volunteer,
        ),
        equals('/volunteer'),
      );
    });

    test('non-volunteer users cannot access /volunteer routes', () {
      expect(
        RouteGuard.evaluate(
          location: '/volunteer/tasks',
          isAuthenticated: true,
          userRole: UserRole.donor,
        ),
        equals('/donor'),
      );
    });

    test('non-NGO users cannot access /ngo routes', () {
      expect(
        RouteGuard.evaluate(
          location: '/ngo',
          isAuthenticated: true,
          userRole: UserRole.volunteer,
        ),
        equals('/volunteer'),
      );
    });

    test('admin users can access all role routes for oversight', () {
      expect(
        RouteGuard.evaluate(
          location: '/admin',
          isAuthenticated: true,
          userRole: UserRole.admin,
        ),
        isNull,
      );

      expect(
        RouteGuard.evaluate(
          location: '/ngo',
          isAuthenticated: true,
          userRole: UserRole.admin,
        ),
        isNull,
      );

      expect(
        RouteGuard.evaluate(
          location: '/volunteer',
          isAuthenticated: true,
          userRole: UserRole.admin,
        ),
        isNull,
      );
    });
  });
}
