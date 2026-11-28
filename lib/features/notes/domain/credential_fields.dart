/// Explicitly labelled fields in one callout, without changing note storage.
/// Ambiguous/duplicate fields deliberately have no quick-copy interpretation.
class CredentialFields {
  final String account, password;
  final bool isEmail;
  const CredentialFields(this.account, this.password, this.isEmail);

  static CredentialFields? parse(String text) {
    String? account, password;
    var isEmail = false;
    final labels = RegExp(
      r'^\s*(email|e-mail|mail|username|user name|login|password|pass|pwd)\s*[:：=] ?(.*)$',
      caseSensitive: false,
    );
    for (final line in text.split('\n')) {
      final match = labels.firstMatch(line);
      if (match == null) continue;
      final label = match.group(1)!.toLowerCase();
      final value = match.group(2)!;
      if (['password', 'pass', 'pwd'].contains(label)) {
        if (password != null || value.isEmpty) return null;
        password = value;
      } else {
        if (account != null || value.trim().isEmpty) return null;
        account = value.trim();
        isEmail = ['email', 'e-mail', 'mail'].contains(label);
      }
    }
    return account == null || password == null
        ? null
        : CredentialFields(account, password, isEmail);
  }
}
