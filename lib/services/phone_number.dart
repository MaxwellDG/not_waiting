/// Normalizes what the user typed into an E.164 number for the backend.
///
/// - "+<digits>" (international): kept as typed, 10-15 digits.
/// - 10 digits: North American, "+1" is added.
/// - 11 digits starting with 1: North American with the country code.
/// Anything else returns null.
String? normalizePhoneNumber(String input) {
  final trimmed = input.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (trimmed.startsWith('+')) {
    return digits.length >= 10 && digits.length <= 15 ? '+$digits' : null;
  }
  if (digits.length == 10) return '+1$digits';
  if (digits.length == 11 && digits.startsWith('1')) return '+$digits';
  return null;
}
