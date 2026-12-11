import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../state/design_session.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/centered_body.dart';
import 'design_request_detail_screen.dart';

/// 종모양 알림 목록. 누르면 읽음 처리하고 해당 의뢰로 이동한다.
class DesignNotificationsScreen extends ConsumerStatefulWidget {
  const DesignNotificationsScreen({super.key});

  @override
  ConsumerState<DesignNotificationsScreen> createState() =>
      _DesignNotificationsScreenState();
}

class _DesignNotificationsScreenState
    extends ConsumerState<DesignNotificationsScreen> {
  late Future<Map<String, dynamic>> _future = _load();

  String get _token => designApiToken(ref) ?? '';

  Future<Map<String, dynamic>> _load() =>
      ref.read(designRepositoryProvider).notifications(_token);

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('알림'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(designRepositoryProvider).markAllRead(_token);
              _reload();
            },
            child: const Text('모두 읽음'),
          ),
        ],
      ),
      body: CenteredBody(
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ErrorRetry(message: '알림을 불러오지 못했어요', onRetry: _reload);
            }
            final items = (snap.data!['items'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
            if (items.isEmpty) {
              return const Center(
                  child: Text('알림이 없어요', style: TextStyle(color: AppColors.muted)));
            }
            return ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final n = items[i];
                final read = n['isRead'] == 1 || n['isRead'] == true;
                return AppCard(
                  color: read ? AppColors.surface : AppColors.brandSelectedBg,
                  onTap: () async {
                    await ref
                        .read(designRepositoryProvider)
                        .markRead(_token, (n['notificationId'] as num).toInt());
                    if (!context.mounted) return;
                    if (n['linkTypeCd'] == 'DESIGN_REQUEST' && n['linkId'] != null) {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => DesignRequestDetailScreen(
                                  requestId: '${n['linkId']}')));
                    }
                    _reload();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (!read)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: const BoxDecoration(
                                  color: AppColors.brand, shape: BoxShape.circle),
                            ),
                          Expanded(
                            child: Text('${n['title']}',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight:
                                        read ? FontWeight.w500 : FontWeight.w700)),
                          ),
                          Text('${n['createdAt']}',
                              style: const TextStyle(
                                  fontSize: 11.5, color: AppColors.muted)),
                        ],
                      ),
                      if (n['bodyTxt'] != null) ...[
                        const SizedBox(height: 4),
                        Text('${n['bodyTxt']}',
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.inkSub)),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
