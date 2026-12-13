import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/app_theme.dart';
import '../state/app_content_provider.dart';
import '../models/accident_info.dart';
import '../models/claim_draft.dart';
import '../state/claim_form_notifier.dart';
import '../widgets/app_widgets.dart';
import 'payout_account_screen.dart';

/// 3단계: 청구정보 입력 (청구종류, 사고유형, 사고/발병일(최초 진료일자), 진단 및 청구내용, 신규/추가청구 구분)
/// 원래 별도 화면이었던 "청구 종류 선택"(통원/입원/처방조제/기타)을 이 화면에 병합했다.
/// 정식 보험사 청구서 서식의 "상해체크/질병체크", "년/월/일", "청구내용" 항목에 대응한다.
class AccidentInfoScreen extends ConsumerStatefulWidget {
  const AccidentInfoScreen({super.key});

  @override
  ConsumerState<AccidentInfoScreen> createState() => _AccidentInfoScreenState();
}

class _AccidentInfoScreenState extends ConsumerState<AccidentInfoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _detailCtrl = TextEditingController();
  static final _dateFormat = DateFormat('yyyy-MM-dd');

  ClaimType? _claimType;
  AccidentCause? _cause;
  DateTime? _accidentDate;
  bool _additionalClaim = false;

  static const Map<ClaimType, IconData> _claimTypeIcons = {
    ClaimType.outpatient: Icons.local_hospital_outlined,
    ClaimType.inpatient: Icons.hotel_outlined,
    ClaimType.prescription: Icons.medication_outlined,
    ClaimType.etc: Icons.more_horiz_rounded,
  };

  @override
  void initState() {
    super.initState();
    final draft = ref.read(claimFormProvider);
    _claimType = draft.claimType;
    final existing = draft.accidentInfo;
    _cause = existing.cause;
    _detailCtrl.text = existing.detail;
    _additionalClaim = existing.additionalClaim;
    if (existing.date.isNotEmpty) {
      _accidentDate = _dateFormat.parse(existing.date);
    }
  }

  @override
  void dispose() {
    _detailCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _accidentDate ?? now,
      firstDate: DateTime(1900),
      lastDate: now,
      locale: const Locale('ko', 'KR'),
    );
    if (!mounted || picked == null) return;
    setState(() => _accidentDate = picked);
  }

  void _onNext() {
    if (!_formKey.currentState!.validate()) return;
    if (_claimType == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('청구종류를 선택해주세요')));
      return;
    }
    if (_cause == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('사고유형을 선택해주세요')));
      return;
    }
    if (_accidentDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('사고/발병일(최초 진료일자)을 선택해주세요')));
      return;
    }

    final notifier = ref.read(claimFormProvider.notifier);
    notifier.setClaimType(_claimType!);
    notifier.setAccidentInfo(
      AccidentInfo(
        cause: _cause,
        date: _dateFormat.format(_accidentDate!),
        detail: _detailCtrl.text.trim(),
        additionalClaim: _additionalClaim,
      ),
    );

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PayoutAccountScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StepScaffold(
      title: '청구정보 입력',
      step: 4,
      bottom: BottomActionBar(
        child: FilledButton(onPressed: _onNext, child: const Text('다음')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ScreenHeading(
              '어떤 진료를 받으셨나요?',
              // 업무포털 컨텐츠 관리 > 앱 문구에서 고칠 수 있다. 비우면 안내 문구 없이 제목만 보인다.
              subtitle: ref.watch(appContentProvider).t('accident.hint').trim().isEmpty ? null : ref.watch(appContentProvider).t('accident.hint'),
            ),
            const SizedBox(height: 22),
            LabeledField(
              label: '청구종류',
              child: GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.6,
                children: [
                  for (final t in ClaimType.values)
                    _ClaimTypeCard(
                      label: t.label,
                      icon: _claimTypeIcons[t] ?? Icons.description_outlined,
                      selected: _claimType == t,
                      onTap: () => setState(() => _claimType = t),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            LabeledField(
              label: '사고유형',
              child: _SegmentedPicker<AccidentCause>(
                values: AccidentCause.values,
                selected: _cause,
                labelOf: (c) => c.label,
                onSelected: (c) => setState(() => _cause = c),
              ),
            ),
            const SizedBox(height: 22),
            LabeledField(
              label: '사고/발병일',
              note: '(최초 진료일자)',
              child: Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  side: const BorderSide(color: AppColors.inputBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _pickDate,
                  child: SizedBox(
                    height: 52,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _accidentDate == null
                                  ? '날짜 선택'
                                  : _dateFormat.format(_accidentDate!),
                              style: TextStyle(
                                fontSize: 16,
                                color: _accidentDate == null
                                    ? AppColors.hint
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                          const Icon(Icons.calendar_today_outlined,
                              size: 20, color: AppColors.muted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            LabeledField(
              label: '진단 및 청구내용',
              child: TextFormField(
                controller: _detailCtrl,
                decoration: const InputDecoration(hintText: '예시) 감기'),
                maxLines: 3,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? '진단 및 청구내용을 입력해주세요'
                    : null,
              ),
            ),
            const SizedBox(height: 22),
            AppCard(
              radius: 14,
              onTap: () => setState(() => _additionalClaim = !_additionalClaim),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('추가청구',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        SizedBox(height: 2),
                        Text(
                          '이전에 접수한 건의 추가 청구라면 켜주세요 (기본: 신규청구)',
                          style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Switch(
                    value: _additionalClaim,
                    onChanged: (v) => setState(() => _additionalClaim = v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClaimTypeCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ClaimTypeCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      radius: 14,
      color: selected ? AppColors.brandSelectedBg : AppColors.surface,
      borderColor: selected ? AppColors.brand : AppColors.border,
      borderWidth: selected ? 1.5 : 1,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: selected ? AppColors.brand : AppColors.fill,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon,
                size: 19, color: selected ? Colors.white : AppColors.muted),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// 회색 트랙 안에서 하나를 고르는 세그먼트 선택 (질병 / 상해 / 교통사고).
class _SegmentedPicker<T> extends StatelessWidget {
  final List<T> values;
  final T? selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  const _SegmentedPicker({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.segmentTrack,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: _segment(values[i])),
          ],
        ],
      ),
    );
  }

  Widget _segment(T value) {
    final on = value == selected;
    return Material(
      color: on ? AppColors.surface : Colors.transparent,
      elevation: on ? 1 : 0,
      shadowColor: AppColors.ink.withValues(alpha: 0.3),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onSelected(value),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Text(
              labelOf(value),
              style: TextStyle(
                fontSize: 15,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: on ? AppColors.ink : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
