import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_client.dart';

class VersionResult {
  final bool forceUpdate;
  final bool updateAvailable;
  final String latestVersion;
  final String storeUrl;
  final String notice;
  const VersionResult({
    required this.forceUpdate,
    required this.updateAvailable,
    required this.latestVersion,
    required this.storeUrl,
    required this.notice,
  });
}

/// 서버(포털 > 시스템 운영 설정 > 앱 버전)에 등록된 최신/최소 버전과 비교한다.
/// 확인에 실패하면 null(=업데이트 요구 없음)이라 네트워크 문제로 앱을 못 쓰는 일은 없다.
class VersionCheck {
  VersionCheck._();

  static String? get _platform {
    if (kIsWeb) return null;
    if (Platform.isAndroid) return 'ANDROID';
    if (Platform.isIOS) return 'IOS';
    if (Platform.isWindows) return 'WINDOWS';
    return null;
  }

  static Future<VersionResult?> check() async {
    final pf = _platform;
    if (pf == null) return null;
    try {
      final info = await PackageInfo.fromPlatform();
      // pubspec 의 1.2.3+4 에서 + 앞부분(1.2.3)이 version 이다.
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/app-version')
          .replace(queryParameters: {'platform': pf, 'version': info.version});
      final res = await http.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return null;
      final m = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      return VersionResult(
        forceUpdate: m['forceUpdate'] == true,
        updateAvailable: m['updateAvailable'] == true,
        latestVersion: (m['latestVersion'] as String?) ?? '',
        storeUrl: (m['storeUrl'] as String?) ?? '',
        notice: (m['notice'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// 강제면 닫을 수 없는 안내, 권유면 '나중에' 가능한 안내를 띄운다.
  static Future<void> showDialogFor(BuildContext context, VersionResult r) {
    final force = r.forceUpdate;
    return showDialog<void>(
      context: context,
      barrierDismissible: !force,
      builder: (ctx) => PopScope(
        canPop: !force,
        child: AlertDialog(
          title: Text(force ? '업데이트가 필요해요' : '새 버전이 나왔어요'),
          content: Text([
            force
                ? '더 안전하고 정확한 이용을 위해 최신 버전으로 업데이트해 주세요.'
                : '최신 버전(${r.latestVersion})으로 업데이트하면 더 편리하게 쓸 수 있어요.',
            if (r.notice.isNotEmpty) r.notice,
          ].join('\n\n')),
          actions: [
            if (!force)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('나중에'),
              ),
            FilledButton(
              onPressed: () async {
                final u = Uri.tryParse(r.storeUrl);
                if (u != null && u.scheme == 'https') {
                  await launchUrl(u, mode: LaunchMode.externalApplication);
                }
                if (!force && ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('업데이트'),
            ),
          ],
        ),
      ),
    );
  }
}
