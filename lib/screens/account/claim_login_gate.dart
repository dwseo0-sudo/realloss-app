import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/platform_features.dart';
import '../../state/account_provider.dart';
import 'account_gate_screen.dart';

/// 보험금 청구를 시작하기 전에 '로그인 필수' 설정을 확인한다.
/// 서버 설정이 켜져 있고 로그인하지 않았다면 안내 후 로그인 화면으로 보낸다.
/// 청구를 계속해도 되면 true, 로그인하지 않고 돌아오면 false.
/// 설정을 받아 오지 못해도 막지 않는다(서버가 서류 업로드와 최종 제출 때 다시 검사한다).
Future<bool> ensureLoginForClaim(BuildContext context, WidgetRef ref) async {
  if (!PlatformFeatures.isMobile) return true;
  final notifier = ref.read(accountProvider.notifier);
  await notifier.loadPublicSettings();
  final a = ref.read(accountProvider);
  if (!a.loginRequired || a.loggedIn) return true;
  if (!context.mounted) return false;

  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('로그인이 필요해요'),
      content: const Text('보험금 청구는 로그인 후 이용할 수 있어요.\n휴대폰 번호 인증으로 간단히 로그인할 수 있어요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('로그인')),
      ],
    ),
  );
  if (go != true || !context.mounted) return false;

  final ok = await Navigator.push<bool>(
      context, MaterialPageRoute(builder: (_) => const AccountGateScreen(popOnDone: true)));
  return ok == true && ref.read(accountProvider).loggedIn;
}
