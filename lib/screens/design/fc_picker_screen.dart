import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../repositories/design_repository.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';

/// 보험설계사(FC) 조회 후 한 명 선택. 선택한 FC 정보(Map)를 pop 결과로 돌려준다.
/// FC 목록은 관리자/FC 프로그램에서 관리하는 DB(fc_agent)를 서버가 내려준다.
class FcPickerScreen extends ConsumerStatefulWidget {
  const FcPickerScreen({super.key});

  @override
  ConsumerState<FcPickerScreen> createState() => _FcPickerScreenState();
}

class _FcPickerScreenState extends ConsumerState<FcPickerScreen> {
  final _ctrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list =
          await ref.read(designRepositoryProvider).searchFc(_ctrl.text.trim());
      if (mounted) setState(() => _items = list);
    } on DesignApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('보험설계사 조회')),
      body: CenteredBody(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: TextField(
                controller: _ctrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: '이름, 소속, 지역으로 검색',
                  suffixIcon: IconButton(
                      icon: const Icon(Icons.search), onPressed: _search),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ErrorRetry(message: _error!, onRetry: _search)
                      : _items.isEmpty
                          ? const Center(
                              child: Text('조회된 보험설계사가 없어요',
                                  style: TextStyle(color: AppColors.muted)))
                          : ListView.separated(
                              padding: const EdgeInsets.all(20),
                              itemCount: _items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final fc = _items[i];
                                return AppCard(
                                  onTap: () => Navigator.pop(context, fc),
                                  child: Row(
                                    children: [
                                      const CircleAvatar(
                                        backgroundColor: AppColors.brandSoft,
                                        child: Icon(Icons.person_outline,
                                            color: AppColors.brand),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text('${fc['name']}',
                                                style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight:
                                                        FontWeight.w700)),
                                            const SizedBox(height: 2),
                                            Text(
                                              [fc['company'], fc['branch'], fc['region']]
                                                  .where((e) =>
                                                      e != null &&
                                                      '$e'.isNotEmpty)
                                                  .join(' · '),
                                              style: const TextStyle(
                                                  fontSize: 13,
                                                  color: AppColors.muted),
                                            ),
                                            if (fc['intro'] != null &&
                                                '${fc['intro']}'.isNotEmpty)
                                              Padding(
                                                padding:
                                                    const EdgeInsets.only(top: 6),
                                                child: Text('${fc['intro']}',
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontSize: 13,
                                                        color:
                                                            AppColors.inkSub)),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right_rounded,
                                          color: AppColors.iconMuted),
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
