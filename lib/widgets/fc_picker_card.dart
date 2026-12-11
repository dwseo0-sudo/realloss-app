import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../core/platform_features.dart';
import '../models/fc_summary.dart';
import '../repositories/fc_repository.dart';
import '../state/claim_form_notifier.dart';
import 'app_widgets.dart';

/// 청구 마지막 단계의 "담당 FC" 카드.
/// 이름 또는 전화번호 뒤 4자리로 검색해 '홍길동(1235)' 형태로 고른다.
/// Windows 에서는 필수: FC 를 검색해 고르거나 '담당 FC 없음'을 선택해야 제출할 수 있다(둘 중 마지막 선택이 적용).
/// 모바일은 기존처럼 선택 사항.
class FcPickerCard extends ConsumerWidget {
  const FcPickerCard({super.key});

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final fc = await showDialog<FcSummary>(
      context: context,
      builder: (_) => const _FcSearchDialog(),
    );
    if (fc != null) ref.read(claimFormProvider.notifier).setFc(fc);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(claimFormProvider);
    final label = draft.fcLabel;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('담당 FC',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              Text(PlatformFeatures.isWindows ? '필수' : '선택',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: PlatformFeatures.isWindows ? FontWeight.w700 : FontWeight.w400,
                      color: PlatformFeatures.isWindows ? AppColors.brand : AppColors.muted)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
              PlatformFeatures.isWindows
                  ? '이 청구를 담당하는 FC(보험설계사)를 검색해서 지정하거나, 담당 FC가 없으면 \'담당 FC 없음\'을 선택하세요.'
                  : '이 청구를 담당하는 FC(보험설계사)가 있다면 검색해서 지정하세요.',
              style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted)),
          const SizedBox(height: 14),
          if (label != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.brandSelectedBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.brand),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person_rounded,
                      size: 20, color: AppColors.brand),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(label,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                      onPressed: () => _pick(context, ref),
                      child: const Text('변경')),
                  IconButton(
                    tooltip: '지정 해제',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () =>
                        ref.read(claimFormProvider.notifier).setFc(null),
                  ),
                ],
              ),
            )
          else if (draft.noFc)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.inputBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person_off_outlined, size: 20, color: AppColors.muted),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('담당 FC 없음',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                      onPressed: () => _pick(context, ref),
                      child: const Text('FC 검색')),
                  IconButton(
                    tooltip: '선택 취소',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => ref.read(claimFormProvider.notifier).setFc(null),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(context, ref),
                      icon: const Icon(Icons.search_rounded, size: 20),
                      label: const Text('담당 FC 검색'),
                    ),
                  ),
                ),
                // Windows 전용: 검색과 별개의 명시적 선택지(검색 결과에 섞지 않는다)
                if (PlatformFeatures.isWindows) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: () => ref.read(claimFormProvider.notifier).setNoFc(),
                        icon: const Icon(Icons.person_off_outlined, size: 20),
                        label: const Text('담당 FC 없음'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          if (PlatformFeatures.isWindows && !draft.fcDecided) ...[
            const SizedBox(height: 10),
            const Text('담당 FC를 선택하거나 \'담당 FC 없음\'을 눌러야 제출할 수 있어요.',
                style: TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.warning)),
          ],
        ],
      ),
    );
  }
}

class _FcSearchDialog extends StatefulWidget {
  const _FcSearchDialog();

  @override
  State<_FcSearchDialog> createState() => _FcSearchDialogState();
}

class _FcSearchDialogState extends State<_FcSearchDialog> {
  final _controller = TextEditingController();
  final _repository = FcRepository();
  Timer? _debounce;
  List<FcSummary> _results = const [];
  bool _loading = false;
  String? _error;
  String _lastQuery = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool _searchable(String q) {
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    final text = q.replaceAll(RegExp(r'[0-9\s()\-]'), '');
    return digits.length == 4 || text.length >= 2;
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (!_searchable(q)) {
      setState(() {
        _results = const [];
        _error = null;
        _lastQuery = '';
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _repository.search(q);
      if (!mounted) return;
      setState(() {
        _results = list;
        _lastQuery = q;
        _loading = false;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'FC를 검색하지 못했습니다. 잠시 후 다시 시도해 주세요.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('담당 FC 검색'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              onChanged: _onChanged,
              decoration: const InputDecoration(
                hintText: '이름 또는 전화번호 뒤 4자리',
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.muted),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger))
            else if (_lastQuery.isEmpty)
              const Text('예) 홍길동  /  1235',
                  style: TextStyle(color: AppColors.muted))
            else if (_results.isEmpty)
              const Text('검색 결과가 없습니다.',
                  style: TextStyle(color: AppColors.muted))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final fc = _results[i];
                    return ListTile(
                      title: Text(fc.label,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle:
                          fc.affiliation.isEmpty ? null : Text(fc.affiliation),
                      onTap: () => Navigator.pop(context, fc),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('닫기')),
      ],
    );
  }
}
