import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/account_controller.dart';

const supportChannel = MethodChannel('com.scribefold.notes/support');
final appInfoProvider = FutureProvider<AppSupportInfo>((ref) async {
  try {
    return AppSupportInfo.fromMap(
      await supportChannel.invokeMapMethod<String, dynamic>('appInfo') ?? {},
    );
  } catch (_) {
    return const AppSupportInfo();
  }
});

class AppSupportInfo {
  final String version, build, device, android;
  const AppSupportInfo({
    this.version = 'Unavailable',
    this.build = 'Unavailable',
    this.device = 'Unavailable',
    this.android = 'Unavailable',
  });
  static String _safe(Object? value) {
    if (value is! String && value is! num) return 'Unavailable';
    final clean = value.toString().replaceAll(
      RegExp(r'[^a-zA-Z0-9 ._()+/-]'),
      '',
    );
    return clean.isEmpty
        ? 'Unavailable'
        : clean.substring(0, clean.length.clamp(0, 80));
  }

  factory AppSupportInfo.fromMap(Map<String, dynamic> m) => AppSupportInfo(
    version: _safe(m['version']),
    build: _safe(m['build']),
    device: _safe(m['device']),
    android: _safe(m['android']),
  );
}

/// Never include exception bodies, account IDs/emails, note text, file paths,
/// clipboard contents, tokens or encryption/recovery material.
String safeSyncCode(String? message) {
  final match = RegExp(r'\[([a-z-]+)/([a-z-]+)\]').firstMatch(message ?? '');
  if (match == null) return 'none';
  const operations = {
    'upload',
    'restore',
    'listener',
    'history',
    'session',
    'connection',
  };
  const codes = {
    'network',
    'access',
    'auth',
    'quota',
    'configuration',
    'data',
    'listener',
    'unknown',
  };
  return operations.contains(match[1]) && codes.contains(match[2])
      ? '${match[1]}/${match[2]}'
      : 'none';
}

String supportReport(
  AppSupportInfo info,
  AccountState account, {
  String steps = '',
}) => [
  'Scribefold problem report',
  'App: ${info.version} (${info.build})',
  'Device: ${info.device}',
  'Android API: ${info.android}',
  'Workspace: ${account.user == null ? 'Local only' : 'Google account connected'}',
  'Sync: ${account.status}',
  'Safe error code: ${safeSyncCode(account.message)}',
  if (steps.trim().isNotEmpty) '\nSteps I entered:\n${steps.trim()}',
].join('\n');
