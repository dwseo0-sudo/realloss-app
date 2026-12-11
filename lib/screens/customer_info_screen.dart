import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../models/customer_info.dart';
import '../state/claim_form_notifier.dart';
import '../widgets/app_widgets.dart';
import 'accident_info_screen.dart';
import '../core/platform_features.dart';
import '../core/web_address_search_stub.dart'
    if (dart.library.html) '../core/web_address_search_web.dart';
import 'address_search_screen.dart';
import '../widgets/address_search_dialog.dart';

/// 3단계: 고객정보 입력 (성명, 주민등록번호, 연락처, 증권번호)
/// 최초진료일은 별도로 받지 않는다 - 뒤 사고정보 입력 단계의 "사고/발병일"이
/// 최초 진료일자를 겸한다 (submit 시점에 accidentInfo.date를 그대로 사용).
class CustomerInfoScreen extends ConsumerStatefulWidget {
  const CustomerInfoScreen({super.key});

  @override
  ConsumerState<CustomerInfoScreen> createState() => _CustomerInfoScreenState();
}

class _CustomerInfoScreenState extends ConsumerState<CustomerInfoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _rrnFrontCtrl = TextEditingController();
  final _rrnBackCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _contractCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _addressDetailCtrl = TextEditingController();
  bool _rrnBackObscured = true;
  // 주민등록번호 앞 6자리를 채우면 뒷자리로, 뒤 7자리를 채우면 휴대폰 번호로 자동 이동한다.
  final _rrnBackFocus = FocusNode();
  final _phoneFocus = FocusNode();

  @override
  void dispose() {
    _rrnBackFocus.dispose();
    _phoneFocus.dispose();
    _nameCtrl.dispose();
    _rrnFrontCtrl.dispose();
    _rrnBackCtrl.dispose();
    _phoneCtrl.dispose();
    _contractCtrl.dispose();
    _addressCtrl.dispose();
    _addressDetailCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchAddress() async {
    FocusScope.of(context).unfocus();
    final String? result;
    if (PlatformFeatures.isWindows) {
      // Windows: WebView 가 없어 서버(카카오 로컬 API 중계)로 검색하는 팝업을 쓴다.
      result = await showAddressSearchDialog(context);
    } else if (kIsWeb) {
      // 팝업 차단을 피하려고 클릭 직후 바로 호출한다.
      result = await searchAddressWeb(
          '${ApiConfig.baseUrl}/api/address-search.html');
    } else {
      result = await Navigator.push<String>(
        context,
        MaterialPageRoute(builder: (_) => const AddressSearchScreen()),
      );
    }
    final address = result;
    if (address != null && address.isNotEmpty) {
      setState(() => _addressCtrl.text = address);
    }
  }

  void _onNext() {
    if (!_formKey.currentState!.validate()) return;

    final rrn = '${_rrnFrontCtrl.text.trim()}-${_rrnBackCtrl.text.trim()}';

    ref.read(claimFormProvider.notifier).setCustomerInfo(
          CustomerInfo(
            name: _nameCtrl.text.trim(),
            residentRegistrationNumber: rrn,
            phone: _phoneCtrl.text.trim(),
            contractNumber: _contractCtrl.text.trim(),
            address:
                '${_addressCtrl.text.trim()} ${_addressDetailCtrl.text.trim()}'
                    .trim(),
          ),
        );

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AccidentInfoScreen()),
    );
  }

  /// 주민등록번호 앞자리(6)/뒷자리(7) 입력. 뒷자리는 기본적으로 마스킹하고
  /// 눈 아이콘으로 확인차 보이게 전환할 수 있게 한다 (민감정보이므로 서버 전송 전까지만
  /// 메모리에 유지되고, 화면 표시는 다른 화면에서는 마스킹된 형태로만 노출한다).
  Widget _rrnFields() {
    return LabeledField(
      label: '주민등록번호',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _rrnFrontCtrl,
                  onChanged: (v) {
                    if (v.length == 6) _rrnBackFocus.requestFocus();
                  },
                  decoration: const InputDecoration(
                    hintText: '앞 6자리',
                    counterText: '',
                  ),
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  maxLength: 6,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  validator: (v) =>
                      (v == null || v.length != 6) ? '6자리를 입력해주세요' : null,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 14, left: 8, right: 8),
                child: Text('–',
                    style: TextStyle(fontSize: 18, color: AppColors.iconMuted)),
              ),
              Expanded(
                child: TextFormField(
                  controller: _rrnBackCtrl,
                  focusNode: _rrnBackFocus,
                  onChanged: (v) {
                    if (v.length == 7) _phoneFocus.requestFocus();
                  },
                  decoration: InputDecoration(
                    hintText: '뒤 7자리',
                    counterText: '',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _rrnBackObscured
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.muted,
                        size: 20,
                      ),
                      tooltip: _rrnBackObscured ? '뒷자리 보기' : '뒷자리 가리기',
                      onPressed: () =>
                          setState(() => _rrnBackObscured = !_rrnBackObscured),
                    ),
                  ),
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  obscureText: _rrnBackObscured,
                  maxLength: 7,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(7),
                  ],
                  validator: (v) =>
                      (v == null || v.length != 7) ? '7자리를 입력해주세요' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.lock_outline_rounded,
                    size: 14, color: AppColors.muted),
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  '청구서 작성에만 쓰이며, 다른 화면에서는 가려서 표시돼요',
                  style: TextStyle(
                      fontSize: 12, height: 1.5, color: AppColors.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final insurerName = ref.watch(claimFormProvider).insurerLabel;

    return StepScaffold(
      title: '고객정보 입력',
      step: 3,
      bottom: BottomActionBar(
        child: FilledButton(onPressed: _onNext, child: const Text('다음')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (insurerName.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppColors.brandSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_rounded,
                          size: 15, color: AppColors.brand),
                      const SizedBox(width: 6),
                      Text(insurerName,
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brand)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            const ScreenHeading('청구인 정보를 알려주세요'),
            const SizedBox(height: 20),
            LabeledField(
              label: '성명',
              child: TextFormField(
                controller: _nameCtrl,
                keyboardType: TextInputType.name,
                decoration: const InputDecoration(hintText: '홍길동'),
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '성명을 입력해주세요' : null,
              ),
            ),
            const SizedBox(height: 18),
            _rrnFields(),
            const SizedBox(height: 18),
            LabeledField(
              label: '휴대폰 번호',
              child: TextFormField(
                controller: _phoneCtrl,
                focusNode: _phoneFocus,
                decoration: const InputDecoration(hintText: '010-0000-0000'),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [PhoneNumberFormatter()],
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return '연락처를 입력해주세요';
                  if (v.replaceAll('-', '').length < 10) {
                    return '휴대폰 번호를 정확히 입력해주세요';
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: '주소',
              child: TextFormField(
                controller: _addressCtrl,
                readOnly: PlatformFeatures.canSearchAddress,
                onTap: PlatformFeatures.canSearchAddress ? _searchAddress : null,
                decoration: InputDecoration(
                  hintText: PlatformFeatures.canSearchAddress
                      ? '눌러서 주소 검색'
                      : PlatformFeatures.isWindows
                          ? '오른쪽 돋보기로 검색하거나 직접 입력'
                          : '도로명 주소를 직접 입력',
                  suffixIcon: PlatformFeatures.canSearchAddress
                      ? const Icon(Icons.search, color: AppColors.iconMuted)
                      : PlatformFeatures.isWindows
                          // Windows: 입력란은 직접 입력도 가능하게 두고(검색이 설정되지 않은 서버 대비), 돋보기로 검색한다.
                          ? IconButton(
                              tooltip: '주소 검색',
                              icon: const Icon(Icons.search, color: AppColors.brand),
                              onPressed: _searchAddress,
                            )
                          : null,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '주소를 검색해주세요' : null,
              ),
            ),
            const SizedBox(height: 10),
            // 상세주소는 선택 입력: 비워 두어도 다음 단계로 넘어간다(검증 없음).
            TextFormField(
              controller: _addressDetailCtrl,
              decoration:
                  const InputDecoration(hintText: '상세 주소 (선택, 동·호수 등)'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: '보험 증권번호',
              note: '(선택)',
              child: TextFormField(
                controller: _contractCtrl,
                decoration: const InputDecoration(hintText: '모르면 비워 두세요'),
                textInputAction: TextInputAction.done,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 숫자만 입력해도 010-1234-5678 형태로 자동 하이픈을 넣는다 (최대 11자리).
class PhoneNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final d = digits.length > 11 ? digits.substring(0, 11) : digits;
    final buf = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 3 || i == 7) buf.write('-');
      buf.write(d[i]);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
