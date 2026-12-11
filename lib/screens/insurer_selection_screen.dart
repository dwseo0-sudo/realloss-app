import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_theme.dart';
import '../models/claim_draft.dart';
import '../models/insurer.dart';
import '../state/claim_form_notifier.dart';
import '../state/insurer_provider.dart';
import '../widgets/app_widgets.dart';
import '../widgets/insurer_logo.dart';
import 'consent_screen.dart';
import 'fax_number_screen.dart';

/// 1단계: 보험사 선택
/// 목록은 서버 API(/api/insurers)에서 받아오는 "네이티브 + 동적 데이터" 방식.
/// 손해보험/생명보험/기타 구역으로 나눠서 보여주고, 상단 탭으로 구역을 걸러볼 수 있다.
class InsurerSelectionScreen extends ConsumerStatefulWidget {
  const InsurerSelectionScreen({super.key});

  @override
  ConsumerState<InsurerSelectionScreen> createState() =>
      _InsurerSelectionScreenState();
}

class _InsurerSelectionScreenState
    extends ConsumerState<InsurerSelectionScreen> {
  String _query = '';
  InsurerCategory? _tab; // null = 전체

  /// 한 번에 청구할 수 있는 보험사 수(서류가 보험사마다 따로 만들어져 전송되므로 상한을 둔다).
  static const int _maxPick = 5;

  /// 선택한 보험사(고른 순서). 첫 번째가 주 보험사.
  final List<Insurer> _picked = [];

  bool _isPicked(Insurer i) => _picked.any((p) => p.code == i.code);

  void _toggle(Insurer insurer) {
    setState(() {
      if (_isPicked(insurer)) {
        _picked.removeWhere((p) => p.code == insurer.code);
      } else if (_picked.length >= _maxPick) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('한 번에 최대 $_maxPick곳까지 선택할 수 있어요.')),
        );
      } else {
        _picked.add(insurer);
      }
    });
  }

  void _next() {
    if (_picked.isEmpty) return;
    ref.read(claimFormProvider.notifier).setInsurers(
          _picked.map((i) => ClaimInsurer(code: i.code, name: i.name)).toList(),
        );
    // 등록된 팩스번호가 없는 보험사는 고객센터에서 안내받은 팩스번호를 보험사별로 먼저 입력받는다.
    final needFax = _picked.where((i) => i.faxRequired).toList();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => needFax.isEmpty
            ? const ConsentScreen()
            : FaxNumberScreen(
                insurer: needFax.first,
                queue: needFax.skip(1).toList(),
                // 첫 번째 보험사(주)가 팩스 입력 대상이면 주 번호, 아니면 함께 청구용 번호로 저장
                isPrimary: needFax.first.code == _picked.first.code,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final insurerListAsync = ref.watch(insurerListProvider);

    return StepScaffold(
      title: '보험사 선택',
      step: 1,
      bottom: BottomActionBar(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _picked.isEmpty ? null : _next,
            child: Text(_picked.isEmpty ? '보험사를 선택해 주세요' : '다음 (${_picked.length}곳 선택)'),
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ScreenHeading('어느 보험사에 청구할까요?'),
                const SizedBox(height: 6),
                const Text(
                  '여러 보험사에 청구하신다면 한 번에 함께 선택하세요. 보험사별로 청구서가 각각 전송됩니다.',
                  style: TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.muted),
                ),
                const SizedBox(height: 14),
                TextField(
                  decoration: const InputDecoration(
                    hintText: '보험사명 검색',
                    prefixIcon:
                        Icon(Icons.search_rounded, color: AppColors.muted),
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _TabChip(
                        label: '전체',
                        selected: _tab == null,
                        onTap: () => setState(() => _tab = null),
                      ),
                      for (final c in InsurerCategory.values) ...[
                        const SizedBox(width: 8),
                        _TabChip(
                          label: c.label,
                          selected: _tab == c,
                          onTap: () => setState(() => _tab = c),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: insurerListAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => ErrorRetry(
                message: '목록을 불러오지 못했습니다',
                onRetry: () => ref.invalidate(insurerListProvider),
              ),
              data: (insurers) {
                final filtered = insurers
                    .where((i) => _query.isEmpty || i.name.contains(_query))
                    .where((i) => _tab == null || i.category == _tab)
                    .toList();

                if (filtered.isEmpty) {
                  return const SingleChildScrollView(
                    child: EmptyState(
                      icon: Icons.search_off_rounded,
                      message: '검색 결과가 없습니다',
                    ),
                  );
                }

                final sections = <InsurerCategory, List<Insurer>>{};
                for (final insurer in filtered) {
                  sections.putIfAbsent(insurer.category, () => []).add(insurer);
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  children: [
                    for (final category in InsurerCategory.values)
                      if (sections[category]?.isNotEmpty ?? false)
                        _CategorySection(
                          category: category,
                          insurers: sections[category]!,
                          isPicked: _isPicked,
                          onSelect: _toggle,
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.ink : AppColors.surface,
      shape: StadiumBorder(
        side:
            BorderSide(color: selected ? AppColors.ink : AppColors.inputBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.inkSub,
            ),
          ),
        ),
      ),
    );
  }
}

class _CategorySection extends StatelessWidget {
  final InsurerCategory category;
  final List<Insurer> insurers;
  final ValueChanged<Insurer> onSelect;
  final bool Function(Insurer) isPicked;

  const _CategorySection({
    required this.category,
    required this.insurers,
    required this.onSelect,
    required this.isPicked,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(category.label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text('${insurers.length}곳',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: insurers.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 100,
            ),
            itemBuilder: (context, index) {
              final insurer = insurers[index];
              return _InsurerTile(
                  insurer: insurer,
                  selected: isPicked(insurer),
                  onTap: () => onSelect(insurer));
            },
          ),
        ],
      ),
    );
  }
}

class _InsurerTile extends StatelessWidget {
  final Insurer insurer;
  final bool selected;
  final VoidCallback onTap;

  const _InsurerTile(
      {required this.insurer, required this.onTap, this.selected = false});

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: _card()),
      if (selected)
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.ink, width: 2),
              ),
            ),
          ),
        ),
      if (selected)
        const Positioned(
          top: 6,
          right: 6,
          child: CircleAvatar(
            radius: 10,
            backgroundColor: AppColors.ink,
            child: Icon(Icons.check_rounded, size: 14, color: Colors.white),
          ),
        ),
    ]);
  }

  Widget _card() {
    return AppCard(
      onTap: onTap,
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          InsurerLogo(
            code: insurer.code,
            name: insurer.name,
            logoUrl: insurer.logoUrl,
            size: 40,
            width: 84,
          ),
          const SizedBox(height: 8),
          Text(
            insurer.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 13, height: 1.3, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
