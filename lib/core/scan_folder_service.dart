import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Windows + 브라더 문서 스캐너(ADS 계열) 연동 1단계: 스캔 폴더 감시.
/// 브라더 프로그램(ControlCenter4 / iPrint&Scan 등)의 "파일로 스캔" 저장 폴더를
/// 이 앱이 감시하다가 새 이미지 파일이 생기면 알려준다.
class ScanFolderService {
  static const _prefKey = 'scan_folder_v1';
  static const _exts = {'.jpg', '.jpeg', '.png'};

  /// 저장된 폴더 경로. 없으면 사용자 사진 폴더 아래 기본 폴더를 만든다.
  static Future<String> getFolder() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final home = Platform.environment['USERPROFILE'] ?? '.';
    final dir = '$home\\Pictures\\실손스캔';
    await Directory(dir).create(recursive: true);
    return dir;
  }

  static Future<void> setFolder(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, path);
  }

  static const _workDirName = 'halona_scan_work';

  /// 스캔 폴더의 파일을 앱 작업 폴더(임시)로 옮기고 스캔 폴더에서는 바로 지운다.
  /// 서류 이미지가 스캔 폴더에 남지 않게 하기 위함. 옮기지 못하면 원본 경로를 그대로 돌려준다.
  static Future<String> takeFile(String path) async {
    try {
      final base = (await getTemporaryDirectory()).path;
      final dir = Directory('$base${Platform.pathSeparator}$_workDirName');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final name = path.split(RegExp(r'[\\/]')).last;
      final dest = '${dir.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}_$name';
      await File(path).copy(dest);
      await deleteQuietly(path);
      return dest;
    } catch (_) {
      return path;
    }
  }

  /// 파일을 지운다(없거나 실패해도 조용히 넘어감).
  static Future<void> deleteQuietly(String path) async {
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }

  /// 앱 작업 폴더에 있는 스캔 사본만 지운다(제출 완료·서류 삭제 때).
  static Future<void> deleteWorkFile(String path) async {
    if (path.contains(_workDirName)) await deleteQuietly(path);
  }

  /// [folder]를 감시해 새로 완성된 이미지 파일 경로를 흘려보낸다.
  /// 스캐너가 파일을 쓰는 중에 읽지 않도록 파일 크기가 안정될 때까지 기다린다.
  static Stream<String> watch(String folder) {
    final controller = StreamController<String>();
    final seen = <String>{};
    StreamSubscription<FileSystemEvent>? sub;

    controller.onListen = () {
      final dir = Directory(folder);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      sub = dir.watch().listen((event) async {
        final path = event.path;
        final lower = path.toLowerCase();
        if (!_exts.any(lower.endsWith)) return;
        if (event is FileSystemDeleteEvent) return;
        if (!seen.add(path)) return;
        if (await _waitUntilStable(path)) {
          if (!controller.isClosed) controller.add(path);
        } else {
          seen.remove(path);
        }
      });
    };
    controller.onCancel = () => sub?.cancel();
    return controller.stream;
  }

  static Future<bool> _waitUntilStable(String path) async {
    final file = File(path);
    var last = -1;
    for (var i = 0; i < 20; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (!file.existsSync()) return false;
      final size = file.lengthSync();
      if (size > 0 && size == last) return true;
      last = size;
    }
    return false;
  }
}
