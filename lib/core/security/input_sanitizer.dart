/// Utility class to sanitize user input and prevent XSS, SQL injection,
/// and invalid data formats.
class InputSanitizer {
  InputSanitizer._();

  static final RegExp _htmlTagPattern = RegExp(r'<[^>]*>', multiLine: true, caseSensitive: false);
  static final RegExp _scriptPattern = RegExp(r'<\s*script[^>]*>[\s\S]*?<\s*/\s*script\s*>', caseSensitive: false);
  static final RegExp _javascriptUriPattern = RegExp(r'javascript\s*:', caseSensitive: false);
  static final RegExp _sqlCommentPattern = RegExp(r'(--|/\*|\*/)', multiLine: true);
  static final RegExp _emailPattern = RegExp(
    r"^[a-zA-Z0-9.a-zA-Z0-9.!#$%&'*+-/=?^_`{|}~]+@[a-zA-Z0-9]+\.[a-zA-Z]+",
  );
  static final RegExp _phonePattern = RegExp(r'^[6-9]\d{9}$');
  static final RegExp _otpPattern = RegExp(r'^\d{4,6}$');

  /// Sanitizes generic text input by stripping script tags, HTML tags, and dangerous SQL characters.
  static String sanitizeText(String? input, {int maxLength = 500}) {
    if (input == null) return '';
    var cleaned = input.trim();

    // 1. Strip script tags with internal body
    cleaned = cleaned.replaceAll(_scriptPattern, '');

    // 2. Strip remaining HTML tags
    cleaned = cleaned.replaceAll(_htmlTagPattern, '');

    // 3. Strip javascript: URI schemes
    cleaned = cleaned.replaceAll(_javascriptUriPattern, '');

    // 4. Strip SQL comment tokens
    cleaned = cleaned.replaceAll(_sqlCommentPattern, '');

    // 5. Enforce max length
    if (cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength);
    }

    return cleaned;
  }

  /// Validates email address format
  static bool isValidEmail(String? email) {
    if (email == null) return false;
    final trimmed = email.trim();
    if (trimmed.isEmpty || trimmed.length > 254) return false;
    return _emailPattern.hasMatch(trimmed);
  }

  /// Validates Indian 10-digit mobile phone format
  static bool isValidPhone(String? phone) {
    if (phone == null) return false;
    final cleaned = phone.replaceAll(RegExp(r'[\s\-\(\)\+]'), '');
    final normalized = cleaned.startsWith('91') && cleaned.length == 12
        ? cleaned.substring(2)
        : (cleaned.startsWith('0') && cleaned.length == 11 ? cleaned.substring(1) : cleaned);
    return _phonePattern.hasMatch(normalized);
  }

  /// Validates password strength (minimum 8 chars, at least 1 uppercase, 1 lowercase, 1 number, 1 special char)
  static bool isStrongPassword(String? password) {
    if (password == null || password.length < 8) return false;
    final hasUppercase = password.contains(RegExp(r'[A-Z]'));
    final hasLowercase = password.contains(RegExp(r'[a-z]'));
    final hasDigit = password.contains(RegExp(r'[0-9]'));
    final hasSpecialChar = password.contains(RegExp(r'[!@#\$%^&*(),.?":{}|<>]'));
    return hasUppercase && hasLowercase && hasDigit && hasSpecialChar;
  }

  /// Validates 4-digit or 6-digit numeric OTP code
  static bool isValidOtp(String? otp, {int expectedLength = 4}) {
    if (otp == null) return false;
    final cleaned = otp.trim();
    if (cleaned.length != expectedLength) return false;
    return _otpPattern.hasMatch(cleaned);
  }
}
