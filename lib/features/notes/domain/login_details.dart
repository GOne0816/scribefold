import 'credential_fields.dart';

/// One platform/account pair. Passwords are intentionally absent from previews
/// and search text; only explicit copy, reveal and export use the raw value.
class LoginDetails {
  final String platform, account, password;
  const LoginDetails({
    this.platform = '',
    this.account = '',
    this.password = '',
  });
  bool get isEmpty =>
      platform.trim().isEmpty && account.trim().isEmpty && password.isEmpty;
  String get preview =>
      [platform, account].where((v) => v.trim().isNotEmpty).join('\n');
  LoginDetails copyWith({
    String? platform,
    String? account,
    String? password,
  }) => LoginDetails(
    platform: platform ?? this.platform,
    account: account ?? this.account,
    password: password ?? this.password,
  );
  Map<String, dynamic> toJson() => {
    'platform': platform,
    'account': account,
    'password': password,
  };
  factory LoginDetails.fromJson(Map<String, dynamic> json) => LoginDetails(
    platform: json['platform'] as String? ?? '',
    account: json['account'] as String? ?? '',
    password: json['password'] as String? ?? '',
  );

  /// Only convert an explicitly labelled pair with no extra prose to discard.
  static LoginDetails? fromLabelledText(String text) {
    final pair = CredentialFields.parse(text);
    if (pair == null) return null;
    var platform = '';
    var foundPlatform = false;
    final service = RegExp(
      r'^\s*(?:platform|site|app|service|website)\s*[:：=] ?(.*)$',
      caseSensitive: false,
    );
    final field = RegExp(
      r'^\s*(?:email|e-mail|mail|username|user name|login|password|pass|pwd)\s*[:：=]',
      caseSensitive: false,
    );
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty || field.hasMatch(line)) continue;
      final match = service.firstMatch(line);
      if (match == null || foundPlatform) return null;
      foundPlatform = true;
      platform = match.group(1)!.trim();
    }
    return LoginDetails(
      platform: platform,
      account: pair.account,
      password: pair.password,
    );
  }
}
