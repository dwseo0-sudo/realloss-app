import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../models/consent_term.dart';
import '../../repositories/design_repository.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import '../../widgets/design_widgets.dart';
import '../../widgets/proposal_analysis_view.dart';

/// 의뢰 상세: 상태, 도착한 제안서 비교, 보험설계사 선택, 선택 후 연락처 확인, 의뢰 취소.
class DesignRequestDetailScreen extends ConsumerStatefulWidget {
  final String requestId;
  const DesignRequestDetailScreen({super.key, required this.requestId});

  @override
  ConsumerState<DesignRequestDetailScreen> createState() =>
      _DesignRequestDetailScreenState();
}

class _DesignRequestDetailScreenState
    extends ConsumerState<DesignRequestDetailScreen> {
  late Future<Map<String, dynamic>> _future = _load();
  bool _busy = false;

  String get _token => designApiToken(ref) ?? '';

  Future<Map<String, dynamic>> _load() async {
    try {
      return await ref
          .read(designRepositoryProvider)
          .detail(_token, widget.requestId);
    } on DesignApiException catch (e) {
      if (e.isUnauthorized) ref.read(designSessionProvider.notifier).clear();
      rethrow;
    }
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _select(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('이 보험설계사를 선택할까요?'),
        content: Text(
            '${p['fcName']} 보험설계사를 선택하면 내 성명과 연락처가 전달되고 상담이 연결돼요. 선택 후에는 바꿀 수 없어요.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
              child: const Text('선택')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(designRepositoryProvider).select(
          _token, widget.requestId, (p['proposalId'] as num).toInt());
      _reload();
    } on DesignApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('의뢰를 취소할까요?'),
        content: const Text('취소하면 보험설계사들에게 종료 알림이 가고, 다시 되돌릴 수 없어요.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('아니요')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
              child: const Text('의뢰 취소')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(designRepositoryProvider).cancel(_token, widget.requestId);
      _reload();
    } on DesignApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _agreeKb() async {
    final repo = ref.read(designRepositoryProvider);
    List<ConsentTerm> terms;
    try {
      terms = await repo.fetchTerms(scope: 'DESIGN_KB');
    } catch (_) {
      _toast('약관을 불러오지 못했습니다.');
      return;
    }
    if (terms.isEmpty || !mounted) return;
    final t = terms.first;
    var checked = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          title: Text(t.title),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.content,
                      style: const TextStyle(fontSize: 13, height: 1.55)),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: checked,
                    onChanged: (v) => setS(() => checked = v ?? false),
                    title: const Text('KB손해보험 정보제공에 동의합니다',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소')),
            FilledButton(
                onPressed: checked ? () => Navigator.pop(context, true) : null,
                style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
                child: const Text('동의')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await repo.agreeKb(_token, widget.requestId);
      _toast('KB손해보험 정보제공에 동의하셨어요');
      _reload();
    } on DesignApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('의뢰 상세'), actions: appBarAccountActions()),
      body: CenteredBody(
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ErrorRetry(message: '${snap.error}', onRetry: _reload);
            }
            final d = snap.data!;
            final status = '${d['status']}';
            final (label, tone) = designStatusInfo(status);
            final proposals = (d['proposals'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
            final canSelect = status == 'OPEN' || status == 'CLOSED';
            final selectedFc = d['selectedFc'] as Map?;

            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('의뢰 ${d['requestNo']}',
                                  style: const TextStyle(
                                      fontSize: 18, fontWeight: FontWeight.w800)),
                            ),
                            StatusBadge(label: label, tone: tone),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                            '제안서 ${d['proposalCount']}/${d['maxProposals']}개 도착 · 마감 ${d['deadlineAt']}',
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  if (selectedFc != null) ...[
                    const SizedBox(height: 12),
                    AppCard(
                      color: AppColors.successSoft,
                      borderColor: AppColors.success,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('연결된 보험설계사',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success)),
                          const SizedBox(height: 8),
                          Text(
                              '${selectedFc['name']} · ${[selectedFc['company'], selectedFc['branch']].where((e) => e != null && '$e'.isNotEmpty).join(' ')}',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                          if (selectedFc['phone'] != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Text('${selectedFc['phone']}',
                                    style: const TextStyle(fontSize: 15)),
                                IconButton(
                                  tooltip: '복사',
                                  icon: const Icon(Icons.copy_rounded, size: 18),
                                  onPressed: () {
                                    Clipboard.setData(ClipboardData(
                                        text: '${selectedFc['phone']}'));
                                    _toast('연락처를 복사했어요');
                                  },
                                ),
                              ],
                            ),
                          ],
                          const Text('보험설계사가 곧 연락드릴 거예요.',
                              style: TextStyle(
                                  fontSize: 13, color: AppColors.inkSub)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  _AnalysisNotice(
                    kbConsent: d['kbConsent'] == true,
                    canAgree: status != 'CANCELED' && status != 'EXPIRED' && !_busy,
                    onAgree: _agreeKb,
                  ),
                  const SizedBox(height: 20),
                  const Text('도착한 제안서',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  if (proposals.isEmpty)
                    const AppCard(
                      child: Text('아직 도착한 제안서가 없어요. 도착하면 알림으로 알려드릴게요.',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                  for (final p in proposals) ...[
                    _ProposalCard(
                      p: p,
                      canSelect: canSelect && p['status'] == 'SUBMITTED' && !_busy,
                      onSelect: () => _select(p),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (canSelect)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton(
                        onPressed: _busy ? null : _cancel,
                        style: TextButton.styleFrom(
                            foregroundColor: AppColors.danger),
                        child: const Text('의뢰 취소'),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProposalCard extends StatelessWidget {
  final Map<String, dynamic> p;
  final bool canSelect;
  final VoidCallback onSelect;
  const _ProposalCard(
      {required this.p, required this.canSelect, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final selected = p['status'] == 'SELECTED';
    final premium = p['monthlyPremium'];
    final fcLine = [p['fcCompany'], p['fcBranch'], p['fcRegion']]
        .where((e) => e != null && '$e'.isNotEmpty)
        .join(' · ');
    return AppCard(
      borderColor: selected ? AppColors.success : null,
      borderWidth: selected ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                  backgroundColor: AppColors.brandSoft,
                  child: Icon(Icons.person_outline, color: AppColors.brand)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['fcName']}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    if (fcLine.isNotEmpty)
                      Text(fcLine,
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              ),
              Text('${p['seqNo']}번째 도착',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 12),
          Text('${p['title']}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          if (premium != null) ...[
            const SizedBox(height: 4),
            Text('월 예상 보험료 ${_won(premium)}원',
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brand)),
          ],
          if (p['summary'] != null && '${p['summary']}'.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('${p['summary']}',
                style: const TextStyle(
                    fontSize: 13.5, height: 1.5, color: AppColors.inkSub)),
          ],
          if (p['analysis'] is Map)
            ProposalAnalysisView(analysis: Map<String, dynamic>.from(p['analysis'] as Map)),
          if (p['detail'] != null && '${p['detail']}'.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text('상세 설계 보기',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${p['detail']}',
                    style: const TextStyle(fontSize: 13, height: 1.55)),
              ],
            ),
          if (selected)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: StatusBadge(label: '선택한 제안서', tone: BadgeTone.success),
            )
          else if (canSelect) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: onSelect, child: const Text('이 보험설계사 선택')),
          ],
        ],
      ),
    );
  }

  static String _won(dynamic v) {
    final s = '${(v as num).toInt()}';
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

/// 보장 분석 안내: KB손해보험 정보제공동의는 KB앱에서 진행되며, 우리 앱은 안내 문구만 보여준다.
class _AnalysisNotice extends StatelessWidget {
  final bool kbConsent;
  final bool canAgree;
  final VoidCallback onAgree;
  const _AnalysisNotice(
      {required this.kbConsent, required this.canAgree, required this.onAgree});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('보장 분석 안내',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              StatusBadge(
                  label: kbConsent ? 'KB 정보제공 동의함' : 'KB 정보제공 미동의',
                  tone: kbConsent ? BadgeTone.success : BadgeTone.neutral),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '보장 분석을 받으려면 KB손해보험 정보제공 동의가 필요해요. KB손해보험 정보제공 동의를 위한 인증 확인 시 담당 보험설계사가 연락을 드릴 수 있습니다.',
            style:
                TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5),
          ),
          if (!kbConsent && canAgree) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onAgree,
              child: const Text('KB손해보험 정보제공 동의하기'),
            ),
          ],
        ],
      ),
    );
  }
}
