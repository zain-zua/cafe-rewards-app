import 'dart:math';

/// A customer's permanent loyalty code: what their QR encodes and what
/// staff type in if the camera won't scan.
///
/// 8 characters from a 32-symbol alphabet with no look-alikes (no 0/O,
/// 1/I), e.g. `K7QM-3XRA`: about a trillion possible codes. It's random,
/// not derived from the user ID, so it reveals nothing about the account.
abstract final class CustomerCode {
  static const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const length = 8;

  /// Prefix inside the QR, so the scanner can tell our codes from any
  /// other QR code (a menu link, a Wi-Fi code...).
  static const qrPrefix = 'cafeloyalty:';

  static final _valid = RegExp('^[$alphabet]{$length}\$');

  /// A new random code. Uses the operating system's secure random source,
  /// so codes can't be predicted.
  static String generate([Random? random]) {
    final rng = random ?? Random.secure();
    return List.generate(
      length,
      (_) => alphabet[rng.nextInt(alphabet.length)],
    ).join();
  }

  static bool isValid(String code) => _valid.hasMatch(code);

  /// For display: `K7QM3XRA` → `K7QM-3XRA`.
  static String format(String code) => code.length == length
      ? '${code.substring(0, 4)}-${code.substring(4)}'
      : code;

  /// Cleans up what staff typed: ignores spaces, dashes and lower case.
  /// Returns null if it still isn't a valid code (e.g. it contains a
  /// 0, O, 1 or I, which codes never use).
  static String? normalize(String input) {
    final cleaned = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    return isValid(cleaned) ? cleaned : null;
  }

  /// What goes inside the QR code.
  static String toQrData(String code) => '$qrPrefix$code';

  /// Reads a scanned QR. Returns null if it isn't one of our codes.
  static String? fromQrData(String data) {
    if (!data.startsWith(qrPrefix)) return null;
    final code = data.substring(qrPrefix.length);
    return isValid(code) ? code : null;
  }
}
