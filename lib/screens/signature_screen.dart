import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:signature/signature.dart';
import '../state/app_content_provider.dart';
import '../state/claim_form_notifier.dart';
import '../core/app_theme.dart';
import '../widgets/app_widgets.dart';
import 'document_upload_screen.dart';

/// 6단계: 손가락 서명 캡처. 정식 청구서 요약페이지의 "청구인 서명"란에 합성된다.
class SignatureScreen extends ConsumerStatefulWidget {
  const SignatureScreen({super.key});

  @override
  ConsumerState<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends ConsumerState<SignatureScreen> {
  late final SignatureController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = SignatureController(
      penStrokeWidth: 3,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
    )..addListener(_onSignatureChanged);
  }

  void _onSignatureChanged() {
    // 서명 유무에 따라 안내 문구 / 다음 버튼 상태를 갱신한다.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onSignatureChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onNext() async {
    if (_controller.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('서명을 입력해주세요')));
      return;
    }

    setState(() => _saving = true);
    try {
      final bytes = await _controller.toPngBytes();
      if (bytes == null) throw Exception('서명 이미지를 만들지 못했습니다');

      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/signature_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes);

      if (!mounted) return;
      ref.read(claimFormProvider.notifier).setSignaturePath(file.path);

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DocumentUploadScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('서명 저장 실패: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEmpty = _controller.isEmpty;

    return StepScaffold(
      title: '청구인 서명',
      step: 6,
      bottom: BottomActionBar(
        child: FilledButton(
          onPressed: (_saving || isEmpty) ? null : _onNext,
          child: _saving ? const ButtonSpinner() : const Text('다음'),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenHeading(
              ref.watch(appContentProvider).t('sign.heading'),
              subtitle: ref.watch(appContentProvider).t('sign.subtitle'),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border:
                      Border.all(color: const Color(0xFFB8C4E6), width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    if (isEmpty)
                      const Center(
                        child: Text('여기에 서명',
                            style:
                                TextStyle(fontSize: 15, color: AppColors.hint)),
                      ),
                    const Positioned(
                      left: 24,
                      right: 24,
                      bottom: 56,
                      child: Divider(color: AppColors.border),
                    ),
                    const Positioned(
                      left: 24,
                      bottom: 26,
                      child: Text('청구인 (서명)',
                          style:
                              TextStyle(fontSize: 13, color: AppColors.muted)),
                    ),
                    Positioned.fill(
                      child: Signature(
                        controller: _controller,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: isEmpty ? null : () => _controller.clear(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('다시 서명'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
