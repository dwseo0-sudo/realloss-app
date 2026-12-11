import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../models/payout_account.dart';
import '../state/claim_form_notifier.dart';
import '../widgets/app_widgets.dart';
import '../widgets/bank_picker.dart';
import 'signature_screen.dart';

/// 5단계: 보험금 수령계좌 입력 (은행/계좌번호/예금주)
/// 수익자는 MVP에서 피보험자(본인)와 동일하다고 가정하며, 예금주명은 정식 서식의
/// "수이름"(수익자 성명) 필드에 그대로 사용된다. 기본값은 성명과 동일하게 채워준다.
class PayoutAccountScreen extends ConsumerStatefulWidget {
  const PayoutAccountScreen({super.key});

  @override
  ConsumerState<PayoutAccountScreen> createState() =>
      _PayoutAccountScreenState();
}

class _PayoutAccountScreenState extends ConsumerState<PayoutAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _bankCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _holderCtrl = TextEditingController();
  final _accountFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final draft = ref.read(claimFormProvider);
    final existing = draft.payoutAccount;
    _bankCtrl.text = existing.bankName;
    _accountCtrl.text = existing.accountNumber;
    _holderCtrl.text = existing.accountHolderName.isNotEmpty
        ? existing.accountHolderName
        : draft.customerInfo.name;
  }

  @override
  void dispose() {
    _bankCtrl.dispose();
    _accountCtrl.dispose();
    _holderCtrl.dispose();
    _accountFocus.dispose();
    super.dispose();
  }

  /// 은행 선택 팝업. 고르면 입력란에 채우고 계좌번호 입력으로 넘어간다.
  Future<void> _pickBank() async {
    FocusScope.of(context).unfocus();
    final bank = await showBankPicker(context, selected: _bankCtrl.text.trim());
    if (bank == null || !mounted) return;
    setState(() => _bankCtrl.text = bank);
    _accountFocus.requestFocus();
  }

  void _onNext() {
    if (!_formKey.currentState!.validate()) return;

    ref.read(claimFormProvider.notifier).setPayoutAccount(
          PayoutAccount(
            bankName: _bankCtrl.text.trim(),
            accountNumber: _accountCtrl.text.trim(),
            accountHolderName: _holderCtrl.text.trim(),
          ),
        );

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SignatureScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StepScaffold(
      title: '보험금 수령계좌',
      step: 5,
      bottom: BottomActionBar(
        child: FilledButton(onPressed: _onNext, child: const Text('다음')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const ScreenHeading(
              '보험금 받을 계좌를 알려주세요',
              subtitle: '보험사가 심사 후 이 계좌로 보험금을 지급해요',
            ),
            const SizedBox(height: 22),
            LabeledField(
              label: '은행명',
              // 눌러서 은행 선택 팝업을 띄운다(직접 입력하지 않는다).
              child: TextFormField(
                controller: _bankCtrl,
                readOnly: true,
                showCursor: false,
                onTap: _pickBank,
                decoration: const InputDecoration(
                  hintText: '은행 선택',
                  suffixIcon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.iconMuted),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '은행을 선택해주세요' : null,
              ),
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: '계좌번호',
              child: TextFormField(
                controller: _accountCtrl,
                focusNode: _accountFocus,
                decoration: const InputDecoration(hintText: "'-' 없이 숫자만"),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '계좌번호를 입력해주세요' : null,
              ),
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: '예금주명',
              child: TextFormField(
                controller: _holderCtrl,
                decoration: const InputDecoration(hintText: '홍길동'),
                textInputAction: TextInputAction.done,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '예금주명을 입력해주세요' : null,
              ),
            ),
            const SizedBox(height: 18),
            const InfoBanner(
              text: '계좌 정보가 틀리면 지급이 늦어질 수 있어요. 한 번 더 확인해 주세요.',
            ),
          ],
        ),
      ),
    );
  }
}
