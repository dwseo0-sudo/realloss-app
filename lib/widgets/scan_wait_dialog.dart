import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../core/scan_folder_service.dart';
import '../core/wia_scan_service.dart';

/// 스캐너 스캔 대기 다이얼로그. 스캔 폴더에 새 이미지가 생길 때마다 목록에 추가하고,
/// "완료"를 누르면 받은 파일 경로 목록을 돌려준다. (여러 장 연속 스캔 가능)
class ScanWaitDialog extends StatefulWidget {
  final String title;

  /// 열자마자 스캐너 스캔을 시작한다(Windows). 서류를 올려둔 상태에서 버튼 한 번으로 끝낸다.
  final bool autoStart;

  /// 스캔이 성공하면 창을 닫고 스캔된 파일을 바로 돌려준다.
  final bool autoClose;

  const ScanWaitDialog({
    super.key,
    required this.title,
    this.autoStart = false,
    this.autoClose = false,
  });

  @override
  State<ScanWaitDialog> createState() => _ScanWaitDialogState();
}

class _ScanWaitDialogState extends State<ScanWaitDialog> {
  final List<String> _received = [];
  String? _folder;
  StreamSubscription<String>? _sub;

  // 앱에서 스캐너(WIA)를 직접 동작시키는 스캔
  bool _scanning = false;
  // 기본은 양면: 서류를 글자가 보이게 넣든 안 보이게 넣든 인쇄된 면을 받고, 빈 면은 자동으로 지운다.
  bool _duplex = true;
  bool _gray = false;
  String? _scanError;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final folder = await ScanFolderService.getFolder();
    if (!mounted) return;
    setState(() => _folder = folder);
    _listen(folder);
    if (widget.autoStart && WiaScanService.isSupported) _scanNow();
  }

  void _listen(String folder) {
    _sub?.cancel();
    _sub = ScanFolderService.watch(folder).listen((path) {
      if (mounted) setState(() => _received.add(path));
    });
  }

  Future<void> _changeFolder() async {
    final dir = await FilePicker.getDirectoryPath();
    if (dir == null) return;
    await ScanFolderService.setFolder(dir);
    if (!mounted) return;
    setState(() => _folder = dir);
    _listen(dir);
  }

  /// 스캐너 자동급지(ADF)에 올린 서류를 앱에서 바로 스캔한다. 파일은 감시 폴더에 저장되어
  /// 폴더 감시가 목록에 추가한다.
  Future<void> _scanNow() async {
    final folder = _folder;
    if (folder == null || _scanning) return;
    setState(() {
      _scanning = true;
      _scanError = null;
    });
    final r = await WiaScanService.scan(
      folder,
      options: WiaScanOptions(duplex: _duplex, grayscale: _gray),
    );
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _scanError = r.ok ? null : r.errorMessage;
    });
    if (widget.autoClose && r.ok && r.files.isNotEmpty) {
      // 스캔한 파일 + (스캐너 본체 버튼 등으로 이미 받은 파일). 같은 파일은 한 번만.
      // 폴더 감시가 같은 파일을 다른 표기의 경로로 알려줄 수 있어 파일 이름으로 중복을 거른다.
      final byName = <String, String>{};
      // (양면 스캔에서 지워진 빈 면은 폴더 감시가 먼저 받았을 수 있으므로 실제로 남아 있는 파일만)
      for (final p in [...r.files, ..._received]) {
        if (!File(p).existsSync()) continue;
        byName.putIfAbsent(p.split(RegExp(r'[\\/]')).last.toLowerCase(), () => p);
      }
      Navigator.pop(context, byName.values.toList());
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.title} 스캔'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '스캐너 자동급지에 서류를 올리고 "스캔 시작"을 누르세요.\n스캐너 버튼으로 스캔해도 저장되면 자동으로 추가됩니다.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            if (WiaScanService.isSupported) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: (_folder == null || _scanning) ? null : _scanNow,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                icon: _scanning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                      )
                    : const Icon(Icons.document_scanner_outlined, size: 20),
                label: Text(_scanning ? '스캔 중...' : (_scanError != null ? '다시 스캔' : '스캔 시작')),
              ),
              Row(
                children: [
                  Checkbox(
                    value: _duplex,
                    onChanged: _scanning ? null : (v) => setState(() => _duplex = v ?? false),
                  ),
                  const Text('양면 스캔 (빈 면 자동 삭제)'),
                  const SizedBox(width: 12),
                  Checkbox(
                    value: _gray,
                    onChanged: _scanning ? null : (v) => setState(() => _gray = v ?? false),
                  ),
                  const Text('흑백(회색조)'),
                ],
              ),
              if (_scanError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(_scanError!,
                      style: const TextStyle(color: AppColors.danger, fontSize: 13, height: 1.35)),
                ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.brandSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _received.isEmpty
                          ? (_scanning ? '스캔 중...' : '스캔 대기 중...')
                          : '${_received.length}장 받음 · 계속 스캔하거나 완료를 누르세요',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.brandSoftText),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('감시 폴더',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 2),
            Text(_folder ?? '...',
                style: const TextStyle(fontSize: 12.5),
                overflow: TextOverflow.ellipsis,
                maxLines: 2),
            TextButton(
              onPressed: _changeFolder,
              child: const Text('폴더 변경'),
            ),
            const Text(
              '앱의 "스캔 시작"은 위 폴더에 JPEG로 저장합니다. 브라더 프로그램으로 스캔할 때는 저장 폴더를 위 폴더로, 형식을 JPEG로 설정해주세요.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, <String>[]),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _received.isEmpty
              ? null
              : () => Navigator.pop(context, List<String>.of(_received)),
          style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
          child: const Text('완료'),
        ),
      ],
    );
  }
}
