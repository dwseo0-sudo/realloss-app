import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import 'centered_body.dart';
import 'home_button.dart';

/// 청구 흐름(보험사 선택 ~ 서류 첨부)의 전체 단계 수.
const int kClaimTotalSteps = 7;

/// 청구 흐름 단계 이름 (1부터).
const List<String> kClaimStepTitles = [
  '보험사 선택',
  '개인정보 동의',
  '고객정보 입력',
  '청구정보 입력',
  '수령계좌',
  '청구인 서명',
  '서류 첨부',
];

/// 이 폭(dp) 이상이면 태블릿/데스크톱 2단 레이아웃(왼쪽 단계 목록 + 오른쪽 입력 화면)을 쓴다.
const double kWideLayoutBreakpoint = 900;

/// 청구 단계 화면 공통 뼈대: 흰 AppBar(뒤로 · 제목 · 홈) + 단계 진행 바 + 하단 고정 버튼 영역.
/// 폭이 넓으면(태블릿/데스크톱) 왼쪽에 단계 목록, 오른쪽에 입력 화면을 보여주는 2단 구성으로 바뀐다.
class StepScaffold extends StatelessWidget {
  final String title;
  final int? step;
  final String? stepCaption;
  final Widget body;
  final Widget? bottom;
  final List<Widget>? actions;

  const StepScaffold({
    super.key,
    required this.title,
    required this.body,
    this.step,
    this.stepCaption,
    this.bottom,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= kWideLayoutBreakpoint;
    if (!wide) {
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: actions ?? const [HomeButton()],
          bottom: step == null
              ? null
              : StepProgressBar(step: step!, caption: stepCaption),
        ),
        body: body,
        // 키보드가 올라오면 하단 버튼(다음 등)이 키보드에 가려지므로 키보드 높이만큼 위로 올린다.
        // (Scaffold는 bottomNavigationBar를 키보드 위로 올려주지 않는다. 특히 iOS에서 가려짐)
        bottomNavigationBar: bottom == null
            ? null
            : Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: bottom,
              ),
      );
    }

    // 넓은 화면: 내용은 가운데 정렬 + 최대 폭 제한, 단계가 있으면 왼쪽에 단계 목록.
    final content = Column(
      children: [
        Expanded(child: CenteredBody(child: body)),
        if (bottom != null)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: bottom!,
            ),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: actions ?? const [HomeButton()],
      ),
      body: step == null
          ? content
          : Row(
              children: [
                _StepSidebar(current: step!, caption: stepCaption),
                const VerticalDivider(width: 1, color: AppColors.border),
                Expanded(child: content),
              ],
            ),
    );
  }
}

/// 2단 레이아웃의 왼쪽 단계 목록 (완료 ✓ / 현재 강조 / 남은 단계).
class _StepSidebar extends StatelessWidget {
  final int current;
  final String? caption;

  const _StepSidebar({required this.current, this.caption});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 280,
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('보험금 청구',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            caption == null || caption!.isEmpty
                ? '$current / $kClaimTotalSteps 단계'
                : '$current / $kClaimTotalSteps 단계 · $caption',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 24),
          for (var i = 1; i <= kClaimTotalSteps; i++)
            _StepTile(
              index: i,
              label: kClaimStepTitles[i - 1],
              state: i < current
                  ? _StepState.done
                  : (i == current ? _StepState.current : _StepState.todo),
            ),
        ],
      ),
    );
  }
}

enum _StepState { done, current, todo }

class _StepTile extends StatelessWidget {
  final int index;
  final String label;
  final _StepState state;

  const _StepTile(
      {required this.index, required this.label, required this.state});

  @override
  Widget build(BuildContext context) {
    final isCurrent = state == _StepState.current;
    final isDone = state == _StepState.done;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: isCurrent ? AppColors.brandSelectedBg : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: Border.all(
            color: isCurrent ? AppColors.brand : Colors.transparent),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (isDone || isCurrent) ? AppColors.brand : AppColors.fill,
            ),
            child: isDone
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text('$index',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? Colors.white : AppColors.muted)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                color: isCurrent ? AppColors.brand : AppColors.inkSub,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// AppBar 아래에 붙는 7칸 단계 진행 바.
class StepProgressBar extends StatelessWidget implements PreferredSizeWidget {
  final int step;
  final String? caption;

  const StepProgressBar({super.key, required this.step, this.caption});

  @override
  Size get preferredSize => const Size.fromHeight(38);

  @override
  Widget build(BuildContext context) {
    final label = caption == null
        ? '$step / $kClaimTotalSteps 단계'
        : '$step / $kClaimTotalSteps 단계 · $caption';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 1; i <= kClaimTotalSteps; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= step ? AppColors.brand : AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(label,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
  }
}

/// 화면 하단 고정 버튼 영역 (흰 배경 + 위쪽 구분선).
class BottomActionBar extends StatelessWidget {
  final Widget child;

  const BottomActionBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: child,
        ),
      ),
    );
  }
}

/// 버튼 안에서 쓰는 작은 로딩 표시.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
    );
  }
}

/// 화면 상단 큰 제목 + 선택적인 보조 설명.
class ScreenHeading extends StatelessWidget {
  final String title;
  final String? subtitle;

  const ScreenHeading(this.title, {super.key, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 22,
            height: 1.4,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: AppColors.ink,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!,
              style: const TextStyle(
                  fontSize: 14, height: 1.55, color: AppColors.muted)),
        ],
      ],
    );
  }
}

/// 입력칸 위에 붙는 라벨. [optional]이 있으면 회색 "(선택)" 같은 보조 문구를 붙인다.
class LabeledField extends StatelessWidget {
  final String label;
  final String? note;
  final Widget child;

  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            children: [
              if (note != null)
                TextSpan(
                  text: ' $note',
                  style: const TextStyle(
                      fontWeight: FontWeight.w400, color: AppColors.muted),
                ),
            ],
          ),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.inkSub,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// 흰 바탕 + 연한 테두리의 둥근 카드.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final double borderWidth;
  final Color color;
  final double radius;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderColor,
    this.borderWidth = 1,
    this.color = AppColors.surface,
    this.radius = AppRadius.card,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
          color: borderColor ?? AppColors.border, width: borderWidth),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

enum BannerTone { info, warning }

/// 파란(또는 주황) 바탕의 안내 문구 상자.
class InfoBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  final BannerTone tone;

  const InfoBanner({
    super.key,
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.tone = BannerTone.info,
  });

  @override
  Widget build(BuildContext context) {
    final bg =
        tone == BannerTone.info ? AppColors.brandSoft : AppColors.warningSoft;
    final fg =
        tone == BannerTone.info ? AppColors.brandSoftText : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 13, height: 1.5, color: fg)),
          ),
        ],
      ),
    );
  }
}

enum BadgeTone { success, warning, danger, neutral, brand }

/// 상태 표시용 작은 알약 모양 배지 (점 + 문구).
class StatusBadge extends StatelessWidget {
  final String label;
  final BadgeTone tone;

  const StatusBadge({super.key, required this.label, required this.tone});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      BadgeTone.success => (AppColors.successSoft, AppColors.success),
      BadgeTone.warning => (AppColors.warningSoft, AppColors.warning),
      BadgeTone.danger => (AppColors.dangerSoft, AppColors.danger),
      BadgeTone.brand => (AppColors.brandSoft, AppColors.brand),
      BadgeTone.neutral => (AppColors.fill, AppColors.muted),
    };
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }
}

/// 목록/데이터를 불러오지 못했을 때의 안내 + 다시 시도 버튼.
class ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorRetry({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                size: 40, color: AppColors.iconMuted),
            const SizedBox(height: 12),
            Text(message,
                style: const TextStyle(fontSize: 15, color: AppColors.muted)),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('다시 시도')),
          ],
        ),
      ),
    );
  }
}

/// 빈 상태 안내 (아이콘 + 문구).
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const EmptyState({super.key, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 32),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.brandSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: AppColors.brand),
          ),
          const SizedBox(height: 16),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: AppColors.muted)),
        ],
      ),
    );
  }
}
