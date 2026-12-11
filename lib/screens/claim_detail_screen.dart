import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/app_theme.dart';
import '../models/claim_detail.dart';
import '../models/claim_document.dart';
import '../models/claim_draft.dart';
import '../core/claim_token_store.dart';
import '../repositories/claim_repository.dart';
import '../state/claim_detail_provider.dart';
import '../state/claim_submission_provider.dart';
import '../widgets/app_widgets.dart';
import '../widgets/home_button.dart';
import '../widgets/insurer_logo.dart';

const Map<String, String> _statusLabels = {
  'DRAFT': '작성중',
  'SUBMITTED': '제출됨',
  'FAX_SENT': '팩스 전송 완료',
  'FAX_FAILED': '팩스 전송 실패',
};

const Map<String, String> _faxStatusLabels = {
  'PENDING': '전송 대기/처리중',
  'SUCCESS': '전송 성공',
  'FAILED': '전송 실패',
  'SKIPPED': '전송 안 함 (테스트 설정)',
};

String _claimTypeLabel(String raw) {
  for (final t in ClaimType.values) {
    if (t.name == raw) return t.label;
  }
  return raw;
}

String _docTypeLabel(String raw) {
  for (final t in ClaimDocumentType.values) {
    if (t.name == raw) return t.label;
  }
  return raw;
}

/// 화면에는 주민등록번호 뒷자리를 보이지 않게 처리한다.
/// (실제 보험사에 전송되는 PDF에는 전체 번호가 그대로 들어간다 - ClaimPdfService 참고)
/// 숫자만 저장된 팩스번호를 읽기 쉽게 하이픈으로 나눈다 (02 / 0505 / 그 외 3자리 지역번호).
String _formatFax(String raw) {
  final d = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length < 8) return raw;
  int head;
  if (d.startsWith('02')) {
    head = 2;
  } else if (d.startsWith('050')) {
    head = 4;
  } else {
    head = 3;
  }
  final tail = d.substring(d.length - 4);
  final mid = d.substring(head, d.length - 4);
  return '${d.substring(0, head)}-$mid-$tail';
}

String _maskRrn(String rrn) {
  final parts = rrn.split('-');
  if (parts.length != 2 || parts[1].isEmpty) return rrn;
  return '${parts[0]}-${parts[1][0]}${'*' * (parts[1].length - 1)}';
}

/// 청구확인 상세: 청구 요약 정보 + 제출한 첨부서류 이미지를 보여준다.
class ClaimDetailScreen extends ConsumerStatefulWidget {
  final String claimId;

  const ClaimDetailScreen({super.key, required this.claimId});

  @override
  ConsumerState<ClaimDetailScreen> createState() => _ClaimDetailScreenState();
}

class _ClaimDetailScreenState extends ConsumerState<ClaimDetailScreen> {
  bool _refreshingFaxStatus = false;

  /// 웹훅을 받을 수 없는 로컬 개발 환경 등에서, 팝빌에 직접 물어봐서
  /// 팩스 전송 상태를 새로고침한다.
  Future<void> _refreshFaxStatus() async {
    setState(() => _refreshingFaxStatus = true);
    try {
      final repository = ref.read(claimRepositoryProvider);
      await repository.refreshFaxStatus(widget.claimId);
      ref.invalidate(claimDetailProvider(widget.claimId));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('팩스 상태를 갱신했습니다')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('상태 조회 실패: $e')));
      }
    } finally {
      if (mounted) setState(() => _refreshingFaxStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(claimDetailProvider(widget.claimId));

    return StepScaffold(
      title: '청구 상세',
      actions: [
        IconButton(
          icon: _refreshingFaxStatus
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
          tooltip: '팩스 상태 새로고침',
          onPressed: _refreshingFaxStatus ? null : _refreshFaxStatus,
        ),
        const HomeButton(),
      ],
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => ErrorRetry(
          message: '청구 정보를 불러오지 못했습니다',
          onRetry: () => ref.invalidate(claimDetailProvider(widget.claimId)),
        ),
        data: (detail) => RefreshIndicator(
          onRefresh: _refreshFaxStatus,
          child: _ClaimDetailBody(detail: detail),
        ),
      ),
    );
  }
}

String _formatCreatedAt(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return '${DateFormat('yyyy.MM.dd HH:mm').format(parsed.toLocal())} 제출';
}

class _ClaimDetailBody extends StatelessWidget {
  final ClaimDetail detail;

  const _ClaimDetailBody({required this.detail});

  @override
  Widget build(BuildContext context) {
    final createdAt = _formatCreatedAt(detail.createdAt);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InsurerLogo(
                      code: detail.insurerCode,
                      name: detail.insurerName,
                      size: 44,
                      width: 72),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${detail.insurerName} · ${_claimTypeLabel(detail.claimType)}',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        if (createdAt.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(createdAt,
                              style: const TextStyle(
                                  fontSize: 13, color: AppColors.muted)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _StatusTimeline(detail: detail),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _SummaryCard(detail: detail),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: '첨부 서류 ',
                  children: [
                    TextSpan(
                      text: '${detail.documents.length}',
                      style: const TextStyle(color: AppColors.brand),
                    ),
                  ],
                ),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (detail.documents.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('첨부된 서류가 없습니다',
                      style: TextStyle(fontSize: 14, color: AppColors.muted)),
                ),
              for (final doc in detail.documents)
                _DocumentTile(claimId: detail.claimId, doc: doc),
            ],
          ),
        ),
      ],
    );
  }
}

enum _StepState { done, active, failed, skipped, todo }

/// 작성 → 제출됨 → 팩스 전송 3단계 진행 표시.
class _StatusTimeline extends StatelessWidget {
  final ClaimDetail detail;

  const _StatusTimeline({required this.detail});

  @override
  Widget build(BuildContext context) {
    final submitted = detail.status != 'DRAFT';
    final fax = detail.faxStatus;

    final _StepState faxState;
    if (detail.status == 'FAX_SENT' || fax == 'SUCCESS') {
      faxState = _StepState.done;
    } else if (detail.status == 'FAX_FAILED' || fax == 'FAILED') {
      faxState = _StepState.failed;
    } else if (fax == 'SKIPPED') {
      faxState = _StepState.skipped;
    } else if (submitted) {
      faxState = _StepState.active;
    } else {
      faxState = _StepState.todo;
    }

    final faxLabel = fax != null
        ? (_faxStatusLabels[fax] ?? fax)
        : (_statusLabels[detail.status] ?? '팩스 전송');

    final steps = [
      ('작성', _StepState.done),
      ('제출됨', submitted ? _StepState.done : _StepState.active),
      (faxState == _StepState.todo ? '팩스 전송' : faxLabel, faxState),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _dot(steps[i].$2),
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(
                          height: 2,
                          color: steps[i + 1].$2 == _StepState.todo
                              ? AppColors.inputBorder
                              : AppColors.brand,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    steps[i].$1,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: _labelColor(steps[i].$2),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Color _labelColor(_StepState s) => switch (s) {
        _StepState.active => AppColors.warning,
        _StepState.failed => AppColors.danger,
        _StepState.skipped || _StepState.todo => AppColors.muted,
        _StepState.done => AppColors.ink,
      };

  Widget _dot(_StepState s) {
    switch (s) {
      case _StepState.done:
        return const _Dot(
            color: AppColors.brand,
            child: Icon(Icons.check_rounded, size: 14, color: Colors.white));
      case _StepState.failed:
        return const _Dot(
            color: AppColors.danger,
            child: Icon(Icons.close_rounded, size: 14, color: Colors.white));
      case _StepState.active:
        return Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: AppColors.warningSoft,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.warning, width: 2),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
                color: AppColors.warning, shape: BoxShape.circle),
          ),
        );
      case _StepState.skipped:
        return const _Dot(
            color: AppColors.switchOff,
            child: Icon(Icons.remove_rounded, size: 14, color: Colors.white));
      case _StepState.todo:
        return Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.inputBorder, width: 2),
          ),
        );
    }
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final Widget child;

  const _Dot({required this.color, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final ClaimDetail detail;

  const _SummaryCard({required this.detail});

  @override
  Widget build(BuildContext context) {
    final contract =
        (detail.contractNumber == null || detail.contractNumber!.isEmpty)
            ? null
            : detail.contractNumber!;
    final rows = <(String, String?)>[
      ('성명', detail.customerName),
      ('주민등록번호', _maskRrn(detail.customerRrn)),
      ('최초진료일', detail.firstTreatmentDate),
      ('연락처', detail.customerPhone),
      ('증권번호', contract),
      if (detail.faxNumber != null && detail.faxNumber!.isNotEmpty)
        (
          detail.faxNumberFromCustomer ? '팩스번호 (직접 입력)' : '팩스번호',
          _formatFax(detail.faxNumber!)
        ),
    ];
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('청구 정보',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  Text(rows[i].$1,
                      style: const TextStyle(
                          fontSize: 14, color: AppColors.muted)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      rows[i].$2 ?? '미입력',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: rows[i].$2 == null
                            ? AppColors.muted
                            : AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 첨부서류는 목록에 제목만 보여주고, 다운로드(보기) 버튼을 눌렀을 때만
/// 이미지를 실제로 불러온다 (여러 장을 한 번에 미리 로드하지 않도록).
class _DocumentTile extends StatelessWidget {
  final String claimId;
  final ClaimDetailDocument doc;

  const _DocumentTile({required this.claimId, required this.doc});

  void _openViewer(BuildContext context) {
    final imageUrl = ClaimRepository.documentFileUrl(claimId, doc.id);
    showDialog(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: InteractiveViewer(
          child: Image.network(
            imageUrl,
            headers: ClaimTokenStore.cachedHeaders(claimId),
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              );
            },
            errorBuilder: (context, error, stack) => const SizedBox(
              height: 160,
              child: Center(child: Text('이미지를 불러올 수 없습니다\n(개인정보 보호를 위해 전송 후 서버에서 삭제될 수 있습니다)',
                  textAlign: TextAlign.center)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = _docTypeLabel(doc.docType);
    return InkWell(
      onTap: () => _openViewer(context),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 54,
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.description_outlined,
                  color: AppColors.iconMuted, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w500)),
                  if (doc.ocrStatus == 'DONE')
                    const Text('인식 완료',
                        style:
                            TextStyle(fontSize: 12, color: AppColors.success)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.download_outlined, color: AppColors.muted),
              tooltip: '$label 다운로드',
              onPressed: () => _openViewer(context),
            ),
          ],
        ),
      ),
    );
  }
}
