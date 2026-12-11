import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart' show DesignApiException;
import '../../state/account_provider.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import 'pin_input.dart';

/// 회원 탈퇴 확인 화면. 삭제/보관 내용을 안내하고 간편인증번호를 한 번 더 확인한 뒤 탈퇴한다.
/// 탈퇴가 끝나면 true 를 돌려주며 닫힌다.
class WithdrawScreen extends ConsumerStatefulWidget {
  const WithdrawScreen({super.key});

  @override
  ConsumerState<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends ConsumerState<WithdrawScreen> {
  final _pin = TextEditingController();
  bool _agree = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _withdraw(String pin) async {
    if (_busy) return;
    if (!_agree) {
      setState(() => _error = '안내 내용을 확인하고 동의해 주세요.');
      _pin.clear();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(accountProvider.notifier).withdraw(pin);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('탈퇴가 완료되었어요'),
          content: const Text('그동안 이용해 주셔서 감사합니다.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('확인'))],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on DesignApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
        _pin.clear();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('회원 탈퇴')),
      body: CenteredBody(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const ScreenHeading('정말 탈퇴하시겠어요?'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(14)),
              child: Text(
                '탈퇴하면 보유 포인트 ${a.balance}P 와 적립·이용 내역이 즉시 삭제되고 복구할 수 없어요.',
                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600, height: 1.5),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '· 삭제: 계정, 간편인증번호, 포인트 잔액, 적립·이용 내역, 광고 시청 기록\n'
              '· 보관: 이미 접수된 보험금 청구 기록은 관련 법령과 보험사 제출 목적에 따라 정해진 기간 보관 후 삭제돼요. 삭제를 원하시면 고객센터로 문의해 주세요.\n'
              '· 탈퇴 후 30일 안에 다시 가입하면 가입 포인트는 지급되지 않아요.',
              style: TextStyle(color: AppColors.muted, height: 1.6, fontSize: 14),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _agree,
              onChanged: _busy ? null : (v) => setState(() => _agree = v ?? false),
              title: const Text('위 내용을 확인했고 탈퇴에 동의합니다.', style: TextStyle(fontSize: 14)),
            ),
            const SizedBox(height: 16),
            const Text('본인 확인을 위해 간편인증번호를 입력해 주세요.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.inkSub, fontSize: 14)),
            const SizedBox(height: 12),
            PinInput(controller: _pin, inline: true, enabled: !_busy, onCompleted: _withdraw),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
    );
  }
}
