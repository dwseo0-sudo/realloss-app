import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../core/platform_features.dart';
import '../../models/consent_term.dart';
import '../../repositories/design_repository.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import '../../widgets/address_search_dialog.dart';
import '../address_search_screen.dart';
import 'design_request_detail_screen.dart';
import 'fc_picker_screen.dart';

/// 보험설계 의뢰 접수 폼. 모바일은 항상 여러 보험설계사에게 의뢰하고,
/// Windows/데스크톱은 보험설계사를 직접 조회·지정해 그 사람에게만 의뢰할 수도 있다.
class DesignRequestFormScreen extends ConsumerStatefulWidget {
  const DesignRequestFormScreen({super.key});

  @override
  ConsumerState<DesignRequestFormScreen> createState() =>
      _DesignRequestFormScreenState();
}

class _DesignRequestFormScreenState
    extends ConsumerState<DesignRequestFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _rrnFrontCtrl = TextEditingController();
  final _rrnBackCtrl = TextEditingController();
  final _rrnBackFocus = FocusNode();
  bool _rrnBackObscured = true;
  final _jobCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _addressDetailCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();

  final Set<String> _interests = {};
  /// 희망 연락 방법(복수 선택): CALL(전화) / KAKAO(카카오톡) / SMS(문자)
  final Set<String> _contacts = {};
  bool _direct = false;
  /// 통신사(필수): 문자 인증으로 들어오면 인증 화면에서 이미 골랐고, 앱 로그인으로 들어오면 여기서 고른다.
  String? _carrier;
  static const _carriers = [['SKT', 'SKT'], ['KT', 'KT'], ['LGU', 'LG U+'], ['MVNO', '알뜰폰']];
  Map<String, dynamic>? _fc;
  bool _agreed = false;
  bool _kbAgreed = false;
  bool _submitting = false;

  late final Future<_FormData> _loader = _load();

  @override
  void initState() {
    super.initState();
    _carrier = ref.read(designSessionProvider).carrier;
  }

  Future<_FormData> _load() async {
    final repo = ref.read(designRepositoryProvider);
    final options = await repo.options();
    final terms = await repo.fetchTerms();
    final kbTerms = await repo.fetchTerms(scope: 'DESIGN_KB');
    return _FormData(
      interests: (options['interests'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      maxProposals: (options['maxProposals'] as num).toInt(),
      deadlineHours: (options['deadlineHours'] as num).toInt(),
      terms: terms,
      kbTerms: kbTerms,
    );
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl, _rrnFrontCtrl, _rrnBackCtrl, _jobCtrl, _addressCtrl, _addressDetailCtrl, _budgetCtrl, _memoCtrl
    ]) {
      c.dispose();
    }
    _rrnBackFocus.dispose();
    super.dispose();
  }

  Future<void> _searchAddress() async {
    FocusScope.of(context).unfocus();
    // Windows: WebView 가 없어 서버(카카오 로컬 API 중계)로 검색하는 팝업을 쓴다.
    final String? result = PlatformFeatures.isWindows
        ? await showAddressSearchDialog(context)
        : await Navigator.push<String>(
            context, MaterialPageRoute(builder: (_) => const AddressSearchScreen()));
    if (result != null && result.isNotEmpty) {
      setState(() => _addressCtrl.text = result);
    }
  }

  Future<void> _pickFc() async {
    final fc = await Navigator.push<Map<String, dynamic>>(
        context, MaterialPageRoute(builder: (_) => const FcPickerScreen()));
    if (fc != null) setState(() => _fc = fc);
  }

  Future<void> _submit(_FormData data) async {
    if (!_formKey.currentState!.validate()) return;
    if (_direct && _fc == null) {
      _toast('의뢰할 보험설계사를 선택해주세요.');
      return;
    }
    if (!_agreed) {
      _toast('필수 약관에 동의해주세요.');
      return;
    }
    final session = ref.read(designSessionProvider);
    if (_carrier == null) {
      _toast('통신사를 선택해주세요.');
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await ref.read(designRepositoryProvider).create(
        session.token!,
        {
          'name': _nameCtrl.text.trim(),
          'phone': session.phone,
          // 생년월일/성별은 서버가 주민등록번호에서 계산한다.
          'rrn': '${_rrnFrontCtrl.text}${_rrnBackCtrl.text}',
          'carrier': _carrier,
          'job': _jobCtrl.text.trim(),
          // 상세주소는 선택 입력(비워도 됨)
          'address': '${_addressCtrl.text.trim()} ${_addressDetailCtrl.text.trim()}'.trim(),
          'contactMethods': _contacts.toList(),
          'interests': _interests.toList(),
          'monthlyBudget': int.tryParse(_budgetCtrl.text.replaceAll(',', '')),
          'memo': _memoCtrl.text.trim(),
          'source': kIsWeb ? 'WEB_APP' : (PlatformFeatures.isWindows ? 'WINDOWS_APP' : 'MOBILE_APP'),
          'mode': _direct ? 'DIRECT' : 'BROADCAST',
          'targetFcId': _direct ? _fc!['id'] : null,
          'consents': [
            for (final t in data.terms) {'code': t.code, 'agreed': _agreed},
            for (final t in data.kbTerms) {'code': t.code, 'agreed': _kbAgreed},
          ],
        },
      );
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('의뢰가 접수되었어요'),
          content: Text(
              '접수번호 ${res['requestNo']}\n'
              '보험설계 의뢰가 잘 접수되어 보험설계사에게 전달되었어요.\n'
              '제안서가 도착하면 알림으로 알려드려요.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context), child: const Text('확인'))
          ],
        ),
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) =>
                DesignRequestDetailScreen(requestId: res['requestId'] as String)),
      );
    } on DesignApiException catch (e) {
      if (e.isUnauthorized) ref.read(designSessionProvider.notifier).clear();
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final phone = ref.watch(designSessionProvider).phone ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('보험설계 의뢰')),
      body: FutureBuilder<_FormData>(
        future: _loader,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorRetry(
                message: '정보를 불러오지 못했어요',
                onRetry: () => Navigator.pop(context));
          }
          final data = snap.data!;
          return CenteredBody(
            child: Column(
              children: [
                Expanded(
                  child: Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        ScreenHeading('인적사항을 알려주세요',
                            subtitle:
                                '보험설계사가 제안서를 보내드려요. 선택하시기 전까지 성명·연락처·주소는 공개되지 않아요.'),
                        const SizedBox(height: 20),
                        if (PlatformFeatures.canPickFc) ...[
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: false, label: Text('여러 설계사에게 의뢰')),
                              ButtonSegment(value: true, label: Text('설계사 직접 선택')),
                            ],
                            selected: {_direct},
                            onSelectionChanged: (s) =>
                                setState(() => _direct = s.first),
                          ),
                          if (_direct) ...[
                            const SizedBox(height: 12),
                            AppCard(
                              onTap: _pickFc,
                              child: Row(
                                children: [
                                  const Icon(Icons.person_search_outlined,
                                      color: AppColors.brand),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _fc == null
                                          ? '보험설계사를 조회해서 선택'
                                          : '${_fc!['name']} · ${[_fc!['company'], _fc!['branch']].where((e) => e != null && '$e'.isNotEmpty).join(' ')}',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: _fc == null
                                              ? AppColors.muted
                                              : AppColors.ink),
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded,
                                      color: AppColors.iconMuted),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                        ],
                        LabeledField(
                          label: '성명',
                          child: TextFormField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(hintText: '홍길동'),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? '성명을 입력해주세요'
                                : null,
                          ),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '휴대폰 번호 (인증 완료)',
                          child: TextFormField(
                            initialValue: phone,
                            readOnly: true,
                            decoration: const InputDecoration(
                              suffixIcon: Icon(Icons.verified_rounded,
                                  color: AppColors.success),
                            ),
                          ),
                        ),
                        if (ref.read(designSessionProvider).carrier == null) ...[
                          const SizedBox(height: 18),
                          LabeledField(
                            label: '통신사',
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final c in _carriers)
                                  ChoiceChip(
                                    label: Text(c[1]),
                                    selected: _carrier == c[0],
                                    onSelected: (v) => setState(() => _carrier = v ? c[0] : null),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        LabeledField(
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
                                      decoration: const InputDecoration(hintText: '앞 6자리', counterText: ''),
                                      keyboardType: TextInputType.number,
                                      textInputAction: TextInputAction.next,
                                      maxLength: 6,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(6),
                                      ],
                                      validator: (v) => (v == null || v.length != 6) ? '6자리를 입력해주세요' : null,
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.only(top: 14, left: 8, right: 8),
                                    child: Text('–', style: TextStyle(fontSize: 18, color: AppColors.iconMuted)),
                                  ),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _rrnBackCtrl,
                                      focusNode: _rrnBackFocus,
                                      decoration: InputDecoration(
                                        hintText: '뒤 7자리',
                                        counterText: '',
                                        suffixIcon: IconButton(
                                          icon: Icon(
                                            _rrnBackObscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                            color: AppColors.muted,
                                            size: 20,
                                          ),
                                          tooltip: _rrnBackObscured ? '뒷자리 보기' : '뒷자리 가리기',
                                          onPressed: () => setState(() => _rrnBackObscured = !_rrnBackObscured),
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
                                      validator: (v) => (v == null || v.length != 7) ? '7자리를 입력해주세요' : null,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                '보험 설계에만 사용하며 암호화해 보관해요. 선택하시기 전까지 설계사에게는 공개되지 않아요.',
                                style: TextStyle(fontSize: 12, height: 1.5, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '직업',
                          note: '(선택)',
                          child: TextFormField(
                            controller: _jobCtrl,
                            decoration:
                                const InputDecoration(hintText: '예: 회사원, 자영업'),
                          ),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '주소',
                          note: '(선택)',
                          child: TextFormField(
                            controller: _addressCtrl,
                            readOnly: PlatformFeatures.canSearchAddress && PlatformFeatures.isMobile,
                            onTap: PlatformFeatures.isMobile ? _searchAddress : null,
                            decoration: InputDecoration(
                              hintText: PlatformFeatures.isMobile
                                  ? '눌러서 주소 검색'
                                  : PlatformFeatures.isWindows
                                      ? '오른쪽 돋보기로 검색하거나 직접 입력'
                                      : '도로명 주소',
                              suffixIcon: PlatformFeatures.isMobile
                                  ? const Icon(Icons.search,
                                      color: AppColors.iconMuted)
                                  : PlatformFeatures.isWindows
                                      ? IconButton(
                                          tooltip: '주소 검색',
                                          icon: const Icon(Icons.search, color: AppColors.brand),
                                          onPressed: _searchAddress,
                                        )
                                      : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _addressDetailCtrl,
                          decoration: const InputDecoration(
                              hintText: '상세 주소 (선택, 동·호수 등)'),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '희망 연락 방법',
                          note: '(복수 선택)',
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final m in const [
                                ['CALL', '전화'],
                                ['KAKAO', '카카오톡'],
                                ['SMS', '문자'],
                              ])
                                FilterChip(
                                  label: Text(m[1]),
                                  selected: _contacts.contains(m[0]),
                                  onSelected: (v) => setState(() {
                                    v ? _contacts.add(m[0]) : _contacts.remove(m[0]);
                                  }),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '관심 보장',
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final i in data.interests)
                                FilterChip(
                                  label: Text('${i['label']}'),
                                  selected: _interests.contains(i['code']),
                                  onSelected: (v) => setState(() {
                                    v
                                        ? _interests.add('${i['code']}')
                                        : _interests.remove('${i['code']}');
                                  }),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '월 보험료 예산',
                          note: '(선택, 원)',
                          child: TextFormField(
                            controller: _budgetCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration:
                                const InputDecoration(hintText: '예: 150000'),
                          ),
                        ),
                        const SizedBox(height: 18),
                        LabeledField(
                          label: '요청사항',
                          note: '(선택)',
                          child: TextFormField(
                            controller: _memoCtrl,
                            maxLines: 4,
                            maxLength: 1000,
                            decoration: const InputDecoration(
                                hintText: '가입 중인 보험, 궁금한 점 등을 적어주세요'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        InfoBanner(
                          text:
                              '제안서는 먼저 도착한 순서대로 최대 ${data.maxProposals}개까지 받아요. 접수 후 약 ${data.deadlineHours}시간 안에 도착한 제안서 중에서 선택할 수 있어요.',
                        ),
                        const SizedBox(height: 18),
                        for (final t in data.terms)
                          AppCard(
                            padding: EdgeInsets.zero,
                            child: ExpansionTile(
                              shape: const Border(),
                              collapsedShape: const Border(),
                              title: Text(
                                  '${t.title} (${t.required ? '필수' : '선택'})',
                                  style: const TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w600)),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              expandedCrossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(t.content,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.55,
                                        color: AppColors.inkSub)),
                              ],
                            ),
                          ),
                        CheckboxListTile(
                          value: _agreed,
                          onChanged: (v) => setState(() => _agreed = v ?? false),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('위 약관에 동의합니다 (필수)',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        for (final t in data.kbTerms) ...[
                          const SizedBox(height: 12),
                          AppCard(
                            padding: EdgeInsets.zero,
                            child: ExpansionTile(
                              shape: const Border(),
                              collapsedShape: const Border(),
                              title: Text('${t.title} (선택)',
                                  style: const TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w600)),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              expandedCrossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(t.content,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.55,
                                        color: AppColors.inkSub)),
                              ],
                            ),
                          ),
                          CheckboxListTile(
                            value: _kbAgreed,
                            onChanged: (v) =>
                                setState(() => _kbAgreed = v ?? false),
                            controlAffinity: ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                                'KB손해보험 정보제공에 동의합니다 (보장 분석 시 필요)',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: const Text(
                                '동의하지 않아도 의뢰는 가능하지만 보장 분석은 제공되지 않아요.',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                BottomActionBar(
                  child: FilledButton(
                    onPressed: _submitting ? null : () => _submit(data),
                    child: _submitting
                        ? const ButtonSpinner()
                        : const Text('의뢰 접수하기'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FormData {
  final List<Map<String, dynamic>> interests;
  final int maxProposals;
  final int deadlineHours;
  final List<ConsentTerm> terms;
  final List<ConsentTerm> kbTerms;
  _FormData({
    required this.interests,
    required this.maxProposals,
    required this.deadlineHours,
    required this.terms,
    required this.kbTerms,
  });
}
