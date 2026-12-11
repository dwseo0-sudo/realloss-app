import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'blank_page.dart';
import 'deskew.dart';
import 'wia_scan_script.dart';

/// 스캔 설정. 기본: 컬러, 200dpi, 단면.
class WiaScanOptions {
  final bool duplex;
  final bool grayscale;
  final int dpi;
  const WiaScanOptions({this.duplex = false, this.grayscale = false, this.dpi = 200});
}

class WiaScanResult {
  /// 저장된 이미지의 전체 경로(스캔 순서대로).
  final List<String> files;

  /// 실패 코드(NO_DEVICE / PAPER_EMPTY / 0x8021xxxx / UNKNOWN / TIMEOUT). 성공이면 null.
  final String? errorCode;

  /// 사용자에게 보여줄 한국어 안내. 성공이면 null.
  final String? errorMessage;

  const WiaScanResult({required this.files, this.errorCode, this.errorMessage});

  bool get ok => errorCode == null;
}

/// Windows 스캔 인터페이스(WIA)로 스캐너(자동급지 ADF)를 직접 동작시킨다.
/// PowerShell 스크립트(tools/wia-scan.ps1 과 같은 내용)를 임시 폴더에 풀어 실행하고,
/// 스캔된 JPEG 를 [outDir] 에 저장한다. 폴더 감시(ScanFolderService)가 같은 폴더를 보고 있으면
/// 저장되는 즉시 서류로 추가된다.
class WiaScanService {
  WiaScanService._();

  /// 새 출력(저장된 면/상태)이 이 시간 동안 전혀 없으면 멈춘 것으로 보고 중단한다.
  /// 면 수가 많아도(양면 40장 이상) 계속 진행되는 동안은 끊지 않는다.
  static const _idleTimeout = Duration(seconds: 120);

  /// 전체 상한(안전장치).
  static const _maxTotal = Duration(minutes: 20);

  static bool get isSupported => !kIsWeb && Platform.isWindows;

  /// 진단 로그: 스캔마다 저장된 면 수, 스캐너 상태, 빈 면 판정을 남긴다. 장수가 맞지 않을 때 확인용.
  static String get logPath => '${Directory.systemTemp.path}\\halona_scan.log';

  static void _log(String line) {
    try {
      File(logPath).writeAsStringSync('${DateTime.now().toIso8601String()} $line\n',
          mode: FileMode.append, encoding: utf8);
    } catch (_) {}
  }

  static Future<WiaScanResult> scan(String outDir, {WiaScanOptions options = const WiaScanOptions()}) async {
    if (!isSupported) {
      return const WiaScanResult(files: [], errorCode: 'UNSUPPORTED', errorMessage: 'Windows에서만 사용할 수 있습니다.');
    }
    final script = File('${Directory.systemTemp.path}\\halona_wia_scan.ps1');
    // PowerShell 5.1 이 UTF-8 로 읽도록 BOM 을 붙인다.
    await script.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(wiaScanScript)]);

    final args = <String>[
      '-NoProfile',
      '-ExecutionPolicy', 'Bypass',
      '-File', script.path,
      '-OutDir', outDir,
      '-Dpi', '${options.dpi}',
      '-Color', options.grayscale ? 'gray' : 'color',
      if (options.duplex) '-Duplex',
    ];

    final Process proc;
    try {
      proc = await Process.start('powershell.exe', args);
    } catch (e) {
      return const WiaScanResult(files: [], errorCode: 'UNKNOWN', errorMessage: 'PowerShell 을 실행하지 못했습니다.');
    }
    final out = StringBuffer();
    final err = StringBuffer();
    final started = DateTime.now();
    var lastActivity = started;
    proc.stdout.transform(utf8.decoder).listen((s) {
      out.write(s);
      lastActivity = DateTime.now();
    });
    proc.stderr.transform(utf8.decoder).listen(err.write);

    // 총 시간이 아니라 "출력이 멈춘 시간"으로 중단 여부를 판단한다(장수가 많아도 진행 중이면 계속).
    var finished = false;
    proc.exitCode.then((_) => finished = true);
    var timedOut = false;
    while (!finished) {
      await Future.delayed(const Duration(milliseconds: 400));
      final now = DateTime.now();
      if (now.difference(lastActivity) > _idleTimeout || now.difference(started) > _maxTotal) {
        timedOut = true;
        proc.kill();
        break;
      }
    }
    if (!timedOut) await proc.exitCode; // 남은 출력이 모두 도착하도록

    final raw = out.toString();
    _log('scan start duplex=${options.duplex} gray=${options.grayscale} dpi=${options.dpi}');
    for (final l in const LineSplitter().convert(raw)) {
      if (l.startsWith('INFO|') || l.startsWith('ERR|')) _log('  script: $l');
    }
    if (err.toString().trim().isNotEmpty) _log('  stderr: ${err.toString().trim()}');

    final WiaScanResult r;
    if (timedOut) {
      final saved = _files(raw, outDir);
      _log('  TIMEOUT: saved ${saved.length} page(s) before it stopped responding');
      r = WiaScanResult(
          files: saved, errorCode: 'TIMEOUT', errorMessage: '스캐너 응답이 없어 중단했습니다. 스캔된 ${saved.length}장은 받았습니다.');
    } else {
      r = parse(raw, outDir, stderr: err.toString());
    }
    var files = r.files;
    _log('  scanned ${files.length} page(s)');
    // 양면 스캔: 인쇄되지 않은 뒷면(빈 면)은 지우고 서류만 남긴다.
    if (options.duplex && files.length > 1) {
      files = await BlankPageDetector.removeBlank(files, log: (l) => _log('  blank: $l'));
      _log('  after blank removal: ${files.length} page(s)');
    }
    // 비뚤게 들어간 서류는 스캐너 본체 스캔처럼 똑바로 보정한다.
    await Deskewer.deskewAll(files);
    return WiaScanResult(files: files, errorCode: r.errorCode, errorMessage: r.errorMessage);
  }

  /// 스크립트 출력(FILE|이름 / ERR|코드|메시지)을 결과로 바꾼다. 테스트하기 쉽도록 분리.
  static WiaScanResult parse(String stdout, String outDir, {String stderr = ''}) {
    final files = _files(stdout, outDir);
    for (final raw in const LineSplitter().convert(stdout)) {
      final line = raw.trim();
      if (!line.startsWith('ERR|')) continue;
      final parts = line.split('|');
      final code = parts.length > 1 ? parts[1] : 'UNKNOWN';
      return WiaScanResult(files: files, errorCode: code, errorMessage: messageFor(code));
    }
    if (files.isEmpty && stderr.trim().isNotEmpty) {
      return const WiaScanResult(files: [], errorCode: 'UNKNOWN', errorMessage: '스캔에 실패했습니다. 스캐너 연결을 확인해주세요.');
    }
    return WiaScanResult(files: files);
  }

  static List<String> _files(String stdout, String outDir) {
    final sep = outDir.endsWith('\\') ? '' : '\\';
    return const LineSplitter()
        .convert(stdout)
        .map((l) => l.trim())
        .where((l) => l.startsWith('FILE|'))
        .map((l) => '$outDir$sep${l.substring(5)}')
        .toList();
  }

  /// WIA 오류 코드 -> 안내 문구.
  static String messageFor(String code) {
    switch (code.toUpperCase()) {
      case 'NO_DEVICE':
        return '스캐너를 찾을 수 없습니다. 전원과 USB/네트워크 연결을 확인해주세요.';
      case 'PAPER_EMPTY':
      case '0X80210003':
        return '스캐너에 서류가 없습니다. 자동급지(ADF)에 서류를 올려주세요.';
      case '0X80210002':
        return '용지가 걸렸습니다. 스캐너의 걸린 용지를 제거해주세요.';
      case '0X80210006':
        return '스캐너가 사용 중입니다. 잠시 후 다시 시도해주세요.';
      case '0X80210016':
        return '스캐너 덮개가 열려 있습니다. 덮개를 닫아주세요.';
      case '0X80210005':
        return '스캐너가 꺼져 있거나 연결되어 있지 않습니다.';
      default:
        return '스캔에 실패했습니다. ($code)';
    }
  }
}
