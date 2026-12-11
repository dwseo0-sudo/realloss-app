import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_theme.dart';

const int _pinLength = 6;

/// 간편인증번호(숫자 6자리) 입력. 자판 대신 화면 숫자 키패드를 쓰고, 숫자 배열은 열 때마다 무작위로 섞인다.
/// 6자리가 채워지면 [onCompleted]를 부른다.
/// - [inline] true: 점 6개와 키패드를 화면에 바로 보여 준다(로그인 화면).
/// - [inline] false: 점 칸만 보이고, 누르면 아래에서 키패드가 올라온다(가입 화면처럼 칸이 여럿일 때).
class PinInput extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;
  final bool enabled;
  final bool autofocus;
  final bool inline;
  final String hint;

  const PinInput({
    super.key,
    required this.controller,
    this.onCompleted,
    this.enabled = true,
    this.autofocus = false,
    this.inline = false,
    this.hint = '숫자 6자리',
  });

  @override
  State<PinInput> createState() => _PinInputState();
}

class _PinInputState extends State<PinInput> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    if (widget.autofocus && !widget.inline) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled) _openSheet();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Dots(length: widget.controller.text.length, controller: widget.controller),
              const SizedBox(height: 16),
              SecurePinPad(
                controller: widget.controller,
                enabled: widget.enabled,
                onCompleted: (v) {
                  Navigator.of(ctx).pop();
                  widget.onCompleted?.call(v);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inline) {
      return Column(
        children: [
          const SizedBox(height: 4),
          _Dots(length: widget.controller.text.length, controller: widget.controller),
          const SizedBox(height: 24),
          SecurePinPad(
            controller: widget.controller,
            enabled: widget.enabled,
            onCompleted: widget.onCompleted,
          ),
        ],
      );
    }
    final len = widget.controller.text.length;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: widget.enabled ? _openSheet : null,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: len == 0
            ? Text(widget.hint, style: const TextStyle(fontSize: 15, color: AppColors.muted))
            : _Dots(length: len, controller: widget.controller),
      ),
    );
  }
}

/// 입력된 자리수를 점으로 보여 준다(숫자는 화면에 드러내지 않는다).
class _Dots extends StatelessWidget {
  final int length;
  final TextEditingController controller;
  const _Dots({required this.length, required this.controller});

  @override
  Widget build(BuildContext context) {
    final n = controller.text.length;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _pinLength; i++)
          Container(
            width: 14,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < n ? AppColors.brand : Colors.transparent,
              border: Border.all(color: i < n ? AppColors.brand : AppColors.border, width: 1.5),
            ),
          ),
      ],
    );
  }
}

/// 숫자 배열이 무작위인 화면 키패드. 「다시 섞기」로 언제든 배열을 새로 섞을 수 있다.
class SecurePinPad extends StatefulWidget {
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onCompleted;

  const SecurePinPad({super.key, required this.controller, this.enabled = true, this.onCompleted});

  @override
  State<SecurePinPad> createState() => _SecurePinPadState();
}

class _SecurePinPadState extends State<SecurePinPad> {
  final _rng = Random.secure();
  late List<String> _digits;

  @override
  void initState() {
    super.initState();
    _digits = _shuffled();
  }

  List<String> _shuffled() => List.generate(10, (i) => '$i')..shuffle(_rng);

  void _reshuffle() => setState(() => _digits = _shuffled());

  void _set(String v) {
    widget.controller.value = TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length));
  }

  void _press(String d) {
    if (!widget.enabled) return;
    final cur = widget.controller.text;
    if (cur.length >= _pinLength) return;
    HapticFeedback.selectionClick();
    final next = cur + d;
    _set(next);
    if (next.length == _pinLength) widget.onCompleted?.call(next);
  }

  void _back() {
    if (!widget.enabled) return;
    final cur = widget.controller.text;
    if (cur.isEmpty) return;
    HapticFeedback.selectionClick();
    _set(cur.substring(0, cur.length - 1));
  }

  Widget _key({required Widget child, required VoidCallback onTap, bool soft = false}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: soft ? AppColors.brandSoft : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: soft ? Colors.transparent : AppColors.border),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onTap: widget.enabled ? onTap : null,
            child: SizedBox(height: 56, child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  Widget _digit(String d) => _key(
        onTap: () => _press(d),
        child: Text(d, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: AppColors.ink)),
      );

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: widget.enabled ? 1 : 0.5,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < 3; r++)
            Row(children: [for (var c = 0; c < 3; c++) _digit(_digits[r * 3 + c])]),
          Row(
            children: [
              _key(
                soft: true,
                onTap: _reshuffle,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shuffle_rounded, size: 18, color: AppColors.brand),
                    SizedBox(height: 2),
                    Text('다시 섞기', style: TextStyle(fontSize: 11, color: AppColors.brand, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              _digit(_digits[9]),
              _key(
                soft: true,
                onTap: _back,
                child: const Icon(Icons.backspace_outlined, size: 22, color: AppColors.brand),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
