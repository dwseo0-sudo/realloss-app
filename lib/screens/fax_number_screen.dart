import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../models/insurer.dart';
import '../state/claim_form_notifier.dart';
import '../widgets/app_widgets.dart';
import 'consent_screen.dart';

/// 1단계(보조): 팩스번호 입력.
/// 등록된 팩스번호가 없는 보험사는 청구 때마다 개인별로 팩스번호가 발급된다.
/// 고객이 고객센터(ARS/상담원)에 전화해 안내받은 번호를 여기에 입력하고, 서버는 그 번호로 팩스를 보낸다.
class FaxNumberScreen extends ConsumerStatefulWidget {
  final Insurer insurer;

  /// 여러 보험사를 한 번에 청구할 때, 이 보험사 다음에 팩스번호를 받아야 하는 보험사들.
  final List<Insurer> queue;

  /// 주(첫 번째) 보험사의 팩스번호인지. false 면 함께 청구하는 보험사용 번호.
  final bool isPrimary;

  const FaxNumberScreen({
    super.key,
    required this.insurer,
    this.queue = const [],
    this.isPrimary = true,
  });

  @override
  ConsumerState<FaxNumberScreen> createState() => _FaxNumberScreenState();
}

class _FaxNumberScreenState extends ConsumerState<FaxNumberScreen> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    // 이전 화면에서 돌아왔을 때 입력해 둔 번호 유지
    final draft = ref.read(claimFormProvider);
    final saved = widget.isPrimary
        ? draft.faxNumber
        : draft.extraInsurers
            .where((e) => e.code == widget.insurer.code)
            .map((e) => e.faxNumber)
            .firstOrNull;
    _controller = TextEditingController(text: saved ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 휴대폰(Android/iOS 앱)에서만 전화 걸기 링크를 쓴다. Windows/웹은 번호를 화면에 보여준다.
  bool get _canDial =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get _digits => _controller.text.replaceAll(RegExp(r'[^0-9]'), '');

  /// 국내 팩스번호: 지역번호/0505 등 포함 8~12자리
  bool get _valid => _digits.length >= 8 && _digits.length <= 12;

  Future<void> _call() async {
    final phone = widget.insurer.callCenterPhone;
    if (phone == null || phone.isEmpty) return;
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    var launched = false;
    try {
      launched = await launchUrl(Uri(scheme: 'tel', path: number));
    } catch (_) {
      launched = false;
    }
    // 전화 앱이 없는 PC(Windows 등)에서는 번호를 복사해 준다.
    if (!launched && mounted) {
      await Clipboard.setData(ClipboardData(text: phone));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('전화를 걸 수 없는 기기입니다. 고객센터 번호($phone)를 복사했습니다.')),
      );
    }
  }

  void _next() {
    if (!_valid) return;
    final notifier = ref.read(claimFormProvider.notifier);
    if (widget.isPrimary) {
      notifier.setFaxNumber(_digits);
    } else {
      notifier.setExtraFax(widget.insurer.code, _digits);
    }
    // 팩스번호가 더 필요한 보험사가 남아 있으면 이어서 입력받는다.
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => widget.queue.isEmpty
            ? const ConsentScreen()
            : FaxNumberScreen(
                insurer: widget.queue.first,
                queue: widget.queue.skip(1).toList(),
                isPrimary: false,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.insurer.name;
    final phone = widget.insurer.callCenterPhone;

    return StepScaffold(
      title: '팩스번호 입력',
      step: 1,
      stepCaption: '팩스번호',
      bottom: BottomActionBar(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _valid ? _next : null,
            child: const Text('다음'),
          ),
        ),
      ),
      // 바깥을 눌러 포커스를 해제하던 GestureDetector 는 쓰지 않는다: 터치스크린에서는 입력창을 누른 직후
      // (손을 뗄 때) 이 onTap 이 같이 실행되어 방금 잡힌 포커스/커서를 바로 해제해 버렸다(마우스는 누르는 순간 포커스되어 문제없음).
      // 스크롤(드래그) 시 키보드를 내리는 것으로 대신한다.
      body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          children: [
            const ScreenHeading('ARS & 상담원을 통해 안내 받은\n팩스번호를 입력해 주세요'),
            const SizedBox(height: 20),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '$name 청구시 개인별로 발급되는 팩스번호가 필요합니다.\n고객센터에 전화해 주세요.',
                    style: const TextStyle(
                        fontSize: 15, height: 1.55, color: AppColors.inkSub),
                  ),
                  const SizedBox(height: 14),
                  if (phone == null || phone.isEmpty)
                    Text('$name 고객센터 번호가 등록되지 않았습니다. 보험사 홈페이지에서 확인해 주세요.',
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.muted))
                  else if (_canDial)
                    FilledButton.icon(
                      onPressed: _call,
                      icon: const Icon(Icons.call_rounded, size: 20),
                      label: Text('$name 고객센터 전화하기'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.successSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.call_rounded,
                              size: 22, color: AppColors.success),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$name 고객센터',
                                    style: const TextStyle(
                                        fontSize: 13, color: AppColors.muted)),
                                SelectableText(phone,
                                    style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.success)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '번호 복사',
                            icon: const Icon(Icons.copy_rounded, size: 20),
                            onPressed: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: phone));
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('고객센터 번호를 복사했습니다.')));
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            LabeledField(
              label: '팩스번호',
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]')),
                  LengthLimitingTextInputFormatter(16),
                ],
                decoration: const InputDecoration(hintText: '팩스번호를 입력해 주세요'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _next(),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                '청구하실 보험사의 팩스번호입니다.\n'
                '① 1번 (음성 ARS)\n'
                '② 1번 (본인 맞으면), 2번 (본인 아니면)\n'
                '③ 0번 (상담사 연결)',
                style: TextStyle(
                    fontSize: 13.5, height: 1.7, color: AppColors.muted),
              ),
            ),
          ],
      ),
    );
  }
}
