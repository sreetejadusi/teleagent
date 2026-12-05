class PhoneNormalizer {
  PhoneNormalizer._();

  static final RegExp _nonDigitOrPlus = RegExp(r'[^\d+]');

  /// Normalizes a phone number into dialable form (keeping leading `+` if provided).
  static String normalize(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';

    var cleaned = trimmed.replaceAll(_nonDigitOrPlus, '');
    if (cleaned.startsWith('00')) {
      cleaned = '+${cleaned.substring(2)}';
    }

    // Keep only a single leading '+'
    final hasPlus = cleaned.startsWith('+');
    final digitsOnly = cleaned.replaceAll('+', '');
    if (digitsOnly.isEmpty) return '';

    return hasPlus ? '+$digitsOnly' : digitsOnly;
  }

  /// Canonical deduplication key so `+91 98765 43210`, `09876543210`, and `9876543210`
  /// map to the same customer record.
  static String dedupeKey(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.length >= 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  static bool isValid(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 7 && digits.length <= 15;
  }

  static String formatDisplay(String input) {
    final norm = normalize(input);
    if (norm.isEmpty) return input;
    if (norm.startsWith('+91') && norm.length == 13) {
      return '+91 ${norm.substring(3, 8)} ${norm.substring(8)}';
    }
    if (!norm.startsWith('+') && norm.length == 10) {
      return '${norm.substring(0, 5)} ${norm.substring(5)}';
    }
    return norm;
  }
}
