import 'package:flutter_test/flutter_test.dart';
import 'package:realloss_claim_app/core/wia_scan_service.dart';

void main() {
  const dir = r'C:\Users\me\Pictures\scan';

  test('FILE 줄을 전체 경로로 바꾼다', () {
    final r = WiaScanService.parse('FILE|scan_1.jpg\r\nFILE|scan_2.jpg\r\n', dir);
    expect(r.ok, isTrue);
    expect(r.files, [r'C:\Users\me\Pictures\scan\scan_1.jpg', r'C:\Users\me\Pictures\scan\scan_2.jpg']);
  });

  test('용지 없음 오류는 안내 문구로 바뀐다', () {
    final r = WiaScanService.parse('ERR|PAPER_EMPTY|no paper in feeder\n', dir);
    expect(r.ok, isFalse);
    expect(r.errorMessage, contains('서류가 없습니다'));
  });

  test('일부 저장 후 오류가 나도 저장된 파일은 유지한다', () {
    final r = WiaScanService.parse('FILE|a.jpg\nERR|0x80210002|jam\n', dir);
    expect(r.files.length, 1);
    expect(r.errorMessage, contains('용지가 걸렸습니다'));
  });

  test('스캐너 없음', () {
    final r = WiaScanService.parse('ERR|NO_DEVICE|scanner not found', dir);
    expect(r.errorCode, 'NO_DEVICE');
    expect(r.errorMessage, contains('스캐너를 찾을 수 없습니다'));
  });
}
