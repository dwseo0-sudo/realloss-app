import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../core/app_theme.dart';

/// Windows 주소 검색 팝업. 서버(/api/address/search, 카카오 로컬 API 중계)로 도로명/지번/건물명을 검색해
/// 목록에서 고르면 선택한 주소 문자열을 돌려준다. 닫으면 null.
Future<String?> showAddressSearchDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _AddressSearchDialog(),
  );
}

class _AddressItem {
  final String road, jibun, building, zonecode;
  const _AddressItem(this.road, this.jibun, this.building, this.zonecode);

  /// 입력란에 채울 문자열: 도로명 우선, 없으면 지번. 건물명이 있으면 뒤에 붙인다.
  String get full {
    final base = road.isNotEmpty ? road : jibun;
    if (building.isNotEmpty && road.isNotEmpty && !base.contains(building)) return '$base ($building)';
    return base;
  }
}

class _AddressSearchDialog extends StatefulWidget {
  const _AddressSearchDialog();

  @override
  State<_AddressSearchDialog> createState() => _AddressSearchDialogState();
}

class _AddressSearchDialogState extends State<_AddressSearchDialog> {
  final _ctrl = TextEditingController();
  List<_AddressItem> _items = const [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _ctrl.text.trim();
    if (q.length < 2) {
      setState(() => _error = '검색어를 2자 이상 입력해주세요.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/api/address/search').replace(queryParameters: {'q': q}))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final list = (jsonDecode(utf8.decode(res.bodyBytes)) as List).cast<Map<String, dynamic>>();
        _items = [
          for (final m in list)
            _AddressItem(
              (m['roadAddress'] ?? '') as String,
              (m['jibunAddress'] ?? '') as String,
              (m['buildingName'] ?? '') as String,
              (m['zonecode'] ?? '') as String,
            ),
        ];
        _searched = true;
      } else {
        _items = const [];
        _error = _messageFrom(res) ?? '주소 검색에 실패했습니다. 주소를 직접 입력해주세요.';
      }
    } catch (_) {
      _items = const [];
      _error = '서버에 연결할 수 없습니다. 주소를 직접 입력해주세요.';
    }
    if (mounted) setState(() => _loading = false);
  }

  String? _messageFrom(http.Response res) {
    try {
      final m = jsonDecode(utf8.decode(res.bodyBytes));
      if (m is Map && m['message'] is String) return m['message'] as String;
    } catch (_) {}
    return null;
  }

  static const _tips = <List<String>>[
    ['도로명 + 건물번호', '판교역로 166, 제주 첨단로 242'],
    ['지역명(동/리) + 번지', '백현동 532, 제주 영평동 2181'],
    ['지역명(동/리) + 건물명(아파트명)', '분당 주공, 연수동 주공3차'],
    ['사서함명 + 번호', '분당우체국사서함 1~100'],
  ];

  void _useExample(String example) {
    // "A, B" 형태의 예시 중 첫 항목을 검색어로 채워 바로 검색한다.
    _ctrl.text = example.split(',').first.trim();
    _search();
  }

  /// 카카오 우편번호 서비스 기본 안내(tip) 형식
  Widget _guide(bool noResult) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (noResult)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text('검색 결과가 없습니다. 아래 방법으로 다시 검색해 보세요.',
                style: TextStyle(color: AppColors.danger, fontSize: 13.5, height: 1.4)),
          ),
        const Text('tip', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 4),
        const Text('아래와 같은 조합으로 검색하면 더욱 정확한 결과가 검색됩니다.',
            style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted)),
        const SizedBox(height: 10),
        for (final t in _tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t[0], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                const SizedBox(height: 2),
                InkWell(
                  onTap: () => _useExample(t[1]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('예) ${t[1]}',
                        style: const TextStyle(fontSize: 13, color: AppColors.brand)),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        const Text('Powered by kakao | 주소 검색 서비스',
            style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF1B2230);
    return Theme(
      data: Theme.of(context).copyWith(
        dialogBackgroundColor: Colors.white,
        textTheme: Theme.of(context).textTheme.apply(bodyColor: ink, displayColor: ink),
        inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
              filled: true,
              fillColor: Colors.white,
            ),
      ),
      child: AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      title: const Text('주소 검색', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: const InputDecoration(hintText: '예) 판교역로 166, 분당 주공, 백현동 532'),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _loading ? null : _search,
                  style: FilledButton.styleFrom(minimumSize: const Size(72, 48)),
                  child: const Text('검색'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13, height: 1.4)),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? SingleChildScrollView(child: _guide(_searched))
                      : ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.divider),
                          itemBuilder: (context, i) {
                            final it = _items[i];
                            return ListTile(
                              onTap: () => Navigator.pop(context, it.full),
                              title: Text(it.road.isNotEmpty ? it.road : it.jibun,
                                  style: const TextStyle(fontWeight: FontWeight.w600, color: ink)),
                              subtitle: Text(
                                [
                                  if (it.road.isNotEmpty && it.jibun.isNotEmpty) it.jibun,
                                  if (it.building.isNotEmpty) it.building,
                                  if (it.zonecode.isNotEmpty) '(${it.zonecode})',
                                ].join('  '),
                                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('닫기')),
      ],
      ),
    );
  }
}
