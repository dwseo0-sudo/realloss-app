import 'package:flutter/material.dart';
import '../core/app_theme.dart';

/// 제안서에 포함된 보장 분석(설계사가 보장분석서에서 정리한 계약/담보). 진단금·치료비·수술비 등 유형별 합계와 계약 목록을 보여준다.
/// [analysis] 는 서버가 내려준 `{contracts, monthlyPremiumTotal, totals}` 이다.
class ProposalAnalysisView extends StatelessWidget {
  final Map<String, dynamic> analysis;
  const ProposalAnalysisView({super.key, required this.analysis});

  static const _typeOrder = ['진단', '치료비', '수술', '입원일당', '사망·후유장해', '실손', '기타'];
  static const _typeTitle = {
    '진단': '진단금',
    '치료비': '치료비',
    '수술': '수술비',
    '입원일당': '입원일당',
    '사망·후유장해': '사망·후유장해',
    '실손': '실손·배상',
    '기타': '기타 보장',
  };

  @override
  Widget build(BuildContext context) {
    final contracts = ((analysis['contracts'] as List?) ?? const []).cast<Map<String, dynamic>>();
    if (contracts.isEmpty) return const SizedBox.shrink();
    final totals = (analysis['totals'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final premium = (analysis['monthlyPremiumTotal'] as num?)?.toInt();
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      title: const Text('보장 분석 보기', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
      subtitle: Text(
        '계약 ${contracts.length}건${premium != null ? ' · 월 보험료 ${_won(premium)}원' : ''}',
        style: const TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final t in _typeOrder)
          if ((totals[t] as List?)?.isNotEmpty ?? false) _TypeBlock(title: _typeTitle[t] ?? t, rows: (totals[t] as List).cast<Map<String, dynamic>>(), initiallyOpen: t == '진단' || t == '치료비' || t == '수술'),
        const SizedBox(height: 10),
        const Text('가입 계약', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final c in contracts) _ContractRow(c),
        const SizedBox(height: 6),
        const Text('위 내용은 설계사가 보장분석서를 바탕으로 정리한 것으로, 실제 보장은 보험증권과 약관을 확인해 주세요.',
            style: TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.4)),
      ],
    );
  }

  static String _won(num v) {
    final s = '${v.toInt()}';
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  /// 136000000 -> "1억 3,600만"
  static String manwon(num? v) {
    if (v == null) return '-';
    final n = v.toInt();
    final eok = n ~/ 100000000;
    final man = (n % 100000000) ~/ 10000;
    final rest = n % 10000;
    final parts = <String>[];
    if (eok > 0) parts.add('${_won(eok)}억');
    if (man > 0) parts.add('${_won(man)}만');
    if (eok == 0 && man == 0 && rest > 0) parts.add('${_won(rest)}원');
    return parts.isEmpty ? '0' : parts.join(' ');
  }
}

class _TypeBlock extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> rows;
  final bool initiallyOpen;
  const _TypeBlock({required this.title, required this.rows, required this.initiallyOpen});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: initiallyOpen,
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            dense: true,
            title: Text('$title (${rows.length}종)', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text('${r['category']}', style: const TextStyle(fontSize: 13, height: 1.35))),
                      const SizedBox(width: 8),
                      Text(ProposalAnalysisView.manwon(r['amount'] as num?),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContractRow extends StatelessWidget {
  final Map<String, dynamic> c;
  const _ContractRow(this.c);

  @override
  Widget build(BuildContext context) {
    final prem = (c['monthlyPremium'] as num?);
    final paidUp = c['paidUp'] == true;
    final pay = [
      if (c['payMethod'] != null) '${c['payMethod']}',
      if (c['payYears'] != null) '${c['payYears']}년',
    ].join(' ');
    final expiry = c['expiry'] != null ? '${c['expiry']}만기' : '';
    final expDate = c['expiryDate'] != null ? '만기일 ${c['expiryDate']}' : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c['insurer']}${c['product'] != null ? ' · ${c['product']}' : ''}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35)),
                Text([pay, expiry, expDate].where((e) => e.isNotEmpty).join(' / '),
                    style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(prem == null ? '-' : '${ProposalAnalysisView._won(prem)}원', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              if (paidUp) const Text('납입완료', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ],
          ),
        ],
      ),
    );
  }
}
