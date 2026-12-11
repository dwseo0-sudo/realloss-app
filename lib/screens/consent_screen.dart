import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../models/consent_term.dart';
import '../state/claim_form_notifier.dart';
import '../state/consent_provider.dart';
import '../widgets/app_widgets.dart';
import 'customer_info_screen.dart';

/// 2단계: 개인정보 수집 및 이용동의.
/// 약관 문구는 서버 DB(consent_term 테이블)에서 받아오므로, 앱 재배포 없이 문구 수정이 가능하다.
/// 필수 항목에 모두 동의해야 "다음단계"로 진행할 수 있다.
/// 각 약관 오른쪽의 화살표를 누르면 전문을 바텀시트로 보여준다.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  final Map<String, bool> _checked = {};

  bool get _allChecked =>
      _checked.values.every((v) => v) && _checked.isNotEmpty;

  bool _allRequiredChecked(List<ConsentTerm> terms) {
    return terms
        .where((t) => t.required)
        .every((t) => _checked[t.code] == true);
  }

  void _toggleAll(List<ConsentTerm> terms, bool value) {
    setState(() {
      for (final t in terms) {
        _checked[t.code] = value;
      }
    });
  }

  void _onDisagree() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('동의가 필요합니다'),
        content: const Text(
          '필수 항목에 동의하지 않으시면 보험금 청구서류 작성 서비스를 이용하실 수 없습니다.\n'
          '이전 화면으로 돌아갑니다.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(); // 다이얼로그 닫기
              final draft = ref.read(claimFormProvider);
              // 팩스번호 입력 화면(보험사별)을 거쳐 왔다면 그 수만큼 더 닫아 보험사 선택 화면으로 돌아간다.
              final faxScreens = (draft.faxNumber != null ? 1 : 0) +
                  draft.extraInsurers.where((e) => e.faxNumber != null).length;
              Navigator.of(context).pop(); // 이전 화면으로
              for (var i = 0; i < faxScreens && Navigator.of(context).canPop(); i++) {
                Navigator.of(context).pop();
              }
            },
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  void _onNext(List<ConsentTerm> terms) {
    if (!_allRequiredChecked(terms)) return;
    ref.read(claimFormProvider.notifier).setConsents(_checked);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CustomerInfoScreen()),
    );
  }

  void _showTerm(ConsentTerm term) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text(term.title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, height: 1.4)),
            const SizedBox(height: 16),
            Text(term.content,
                style: const TextStyle(
                    fontSize: 14, height: 1.65, color: AppColors.inkSub)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final termsAsync = ref.watch(consentTermsProvider);
    final insurerName = ref.watch(claimFormProvider).insurerLabel;
    final ready = termsAsync.valueOrNull != null &&
        _allRequiredChecked(termsAsync.valueOrNull!);

    return StepScaffold(
      title: '개인정보 동의',
      step: 2,
      stepCaption:
          (insurerName == null || insurerName.isEmpty) ? null : insurerName,
      bottom: termsAsync.hasValue
          ? BottomActionBar(
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _onDisagree,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.fill,
                        foregroundColor: AppColors.inkSub,
                        textStyle: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      child: const Text('동의하지 않음'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed:
                          ready ? () => _onNext(termsAsync.valueOrNull!) : null,
                      child: const Text('다음단계'),
                    ),
                  ),
                ],
              ),
            )
          : null,
      body: termsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => ErrorRetry(
          message: '약관을 불러오지 못했습니다',
          onRetry: () => ref.invalidate(consentTermsProvider),
        ),
        data: (terms) {
          for (final t in terms) {
            _checked.putIfAbsent(t.code, () => false);
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const ScreenHeading('청구서 작성을 위해\n동의가 필요해요'),
              const SizedBox(height: 20),
              AppCard(
                onTap: () => _toggleAll(terms, !_allChecked),
                borderColor: AppColors.brand,
                borderWidth: 1.5,
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    _CheckCircle(checked: _allChecked),
                    const SizedBox(width: 12),
                    const Text('전체동의',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Text(
                  '귀하는 아래 사항의 동의를 거부할 수 있습니다. '
                  '다만 필수 항목에 동의하지 않을 경우 정상적인 서비스 이용이 불가능할 수 있습니다.',
                  style: TextStyle(
                      fontSize: 13, height: 1.6, color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < terms.length; i++) ...[
                      if (i > 0) const Divider(),
                      _TermRow(
                        term: terms[i],
                        checked: _checked[terms[i].code] ?? false,
                        onToggle: () => setState(() => _checked[terms[i].code] =
                            !(_checked[terms[i].code] ?? false)),
                        onView: () => _showTerm(terms[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CheckCircle extends StatelessWidget {
  final bool checked;

  const _CheckCircle({required this.checked});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? AppColors.brand : Colors.transparent,
        border:
            checked ? null : Border.all(color: AppColors.checkOff, width: 2),
      ),
      child: checked
          ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
          : null,
    );
  }
}

class _TermRow extends StatelessWidget {
  final ConsentTerm term;
  final bool checked;
  final VoidCallback onToggle;
  final VoidCallback onView;

  const _TermRow({
    required this.term,
    required this.checked,
    required this.onToggle,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 4, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_rounded,
                      size: 22,
                      color: checked ? AppColors.brand : AppColors.checkOff),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: term.required ? '[필수] ' : '[선택] ',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: term.required
                                  ? AppColors.brand
                                  : AppColors.muted,
                            ),
                          ),
                          TextSpan(text: term.title),
                        ],
                      ),
                      style: const TextStyle(fontSize: 14, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: onView,
          tooltip: '약관 보기',
          icon: const Icon(Icons.chevron_right_rounded,
              color: AppColors.iconMuted),
        ),
      ],
    );
  }
}
