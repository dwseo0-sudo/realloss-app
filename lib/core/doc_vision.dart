import 'dart:math' as math;
import 'dart:typed_data';

/// 문서 네 모서리(정규화 0~1, 똑바로 세운 화면 기준). 순서: 좌상, 우상, 우하, 좌하.
class DocQuad {
  final List<double> p; // x0,y0,x1,y1,x2,y2,x3,y3
  const DocQuad(this.p);

  double get area {
    var a = 0.0;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      a += p[i * 2] * p[j * 2 + 1] - p[j * 2] * p[i * 2 + 1];
    }
    return a.abs() / 2;
  }

  /// 다른 사각형과 모서리가 가장 많이 움직인 거리(정규화).
  double maxShift(DocQuad o) {
    var m = 0.0;
    for (var i = 0; i < 4; i++) {
      final dx = p[i * 2] - o.p[i * 2], dy = p[i * 2 + 1] - o.p[i * 2 + 1];
      m = math.max(m, math.sqrt(dx * dx + dy * dy));
    }
    return m;
  }

  double get cx => (p[0] + p[2] + p[4] + p[6]) / 4;
  double get cy => (p[1] + p[3] + p[5] + p[7]) / 4;
}

/// 카메라 프레임에서 문서 모서리를 찾고 선명도를 재는 순수 Dart 도구(외부 라이브러리 없음).
class DocVision {
  DocVision._();

  /// 흰 종이가 배경(책상 등) 위에 놓인 경우의 모서리 검출. 못 찾으면 null.
  /// [gray] 는 똑바로 세운 작은 이미지(w x h, 보통 긴 변 ~260).
  /// [chroma] 는 같은 크기의 색 진한 정도(0=무채색). 흰 종이는 무채색이라, 갈색 바닥/나무 같은 유색 배경을 걸러 낸다.
  static DocQuad? detect(Uint8List gray, int w, int h, {Uint8List? chroma, int chromaMax = 26}) {
    final g = _boxBlur(_boxBlur(gray, w, h), w, h);
    final c = chroma == null ? null : _boxBlur(_boxBlur(chroma, w, h), w, h);
    final hist = List<int>.filled(256, 0);
    for (final v in g) {
      hist[v]++;
    }
    final t = _otsu(hist, g.length);
    if (t < 40 || t > 225) return null;

    // 종이 후보: 밝고(Otsu) 무채색인 픽셀
    final mask = Uint8List(w * h);
    for (var i = 0; i < w * h; i++) {
      if (g[i] > t && (c == null || c[i] <= chromaMax)) mask[i] = 1;
    }

    // 후보 중 가장 큰 덩어리
    final label = Int32List(w * h);
    var best = 0, bestId = 0, id = 0;
    final stack = Int32List(w * h);
    for (var s = 0; s < w * h; s++) {
      if (mask[s] == 0 || label[s] != 0) continue;
      id++;
      var sp = 0, count = 0;
      stack[sp++] = s;
      label[s] = id;
      while (sp > 0) {
        final p = stack[--sp];
        count++;
        final x = p % w, y = p ~/ w;
        if (x > 0 && mask[p - 1] == 1 && label[p - 1] == 0) {
          label[p - 1] = id;
          stack[sp++] = p - 1;
        }
        if (x < w - 1 && mask[p + 1] == 1 && label[p + 1] == 0) {
          label[p + 1] = id;
          stack[sp++] = p + 1;
        }
        if (y > 0 && mask[p - w] == 1 && label[p - w] == 0) {
          label[p - w] = id;
          stack[sp++] = p - w;
        }
        if (y < h - 1 && mask[p + w] == 1 && label[p + w] == 0) {
          label[p + w] = id;
          stack[sp++] = p + w;
        }
      }
      if (count > best) {
        best = count;
        bestId = id;
      }
    }
    final frac = best / (w * h);
    if (frac < 0.12 || frac > 0.97) return null;

    // 덩어리의 가장자리 점들 -> 볼록 껍질 -> 4각형으로 줄이기(잘못 튀어나온 곳에 끌려가 마름모가 되는 것을 막는다)
    final pts = <List<double>>[];
    for (var i = 0; i < w * h; i++) {
      if (label[i] != bestId) continue;
      final x = i % w, y = i ~/ w;
      final edge = x == 0 || y == 0 || x == w - 1 || y == h - 1 ||
          label[i - 1] != bestId || label[i + 1] != bestId || label[i - w] != bestId || label[i + w] != bestId;
      if (edge) pts.add([x + 0.5, y + 0.5]);
    }
    if (pts.length < 8) return null;
    final hull = _hull(pts);
    if (hull.length < 4) return null;
    final four = _fitFour(hull);
    if (four == null) return null;

    // 좌상, 우상, 우하, 좌하 순서로 정렬
    four.sort((a, b) => a[1].compareTo(b[1]));
    final top = [four[0], four[1]]..sort((a, b) => a[0].compareTo(b[0]));
    final bottom = [four[2], four[3]]..sort((a, b) => a[0].compareTo(b[0]));
    final o = [top[0], top[1], bottom[1], bottom[0]];

    // 모양 검증: 각 모서리가 직각에 가깝고, 변 길이가 극단적이지 않고, 덩어리가 사각형을 잘 채워야 한다.
    for (var i = 0; i < 4; i++) {
      final p0 = o[(i + 3) % 4], p1 = o[i], p2 = o[(i + 1) % 4];
      final ax = p0[0] - p1[0], ay = p0[1] - p1[1], bx = p2[0] - p1[0], by = p2[1] - p1[1];
      final la = math.sqrt(ax * ax + ay * ay), lb = math.sqrt(bx * bx + by * by);
      if (la < 4 || lb < 4) return null;
      final cosA = (ax * bx + ay * by) / (la * lb);
      if (cosA.abs() > 0.5) return null; // 60~120도 밖이면 마름모/찌그러진 모양
    }
    double side(int a, int b) => math.sqrt(math.pow(o[a][0] - o[b][0], 2) + math.pow(o[a][1] - o[b][1], 2)).toDouble();
    final sides = [side(0, 1), side(1, 2), side(2, 3), side(3, 0)];
    final minS = sides.reduce(math.min), maxS = sides.reduce(math.max);
    if (minS / maxS < 0.2) return null;

    double cl(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
    final q = DocQuad([
      for (final p in o) ...[cl(p[0] / w), cl(p[1] / h)]
    ]);
    final quadPx = q.area * w * h;
    if (quadPx <= 0 || best / quadPx < 0.8) return null;
    return q;
  }

  /// 볼록 껍질(단조 체인).
  static List<List<double>> _hull(List<List<double>> pts) {
    final p = List<List<double>>.of(pts)
      ..sort((a, b) => a[0] != b[0] ? a[0].compareTo(b[0]) : a[1].compareTo(b[1]));
    double cross(List<double> o, List<double> a, List<double> b) =>
        (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
    final lower = <List<double>>[];
    for (final x in p) {
      while (lower.length >= 2 && cross(lower[lower.length - 2], lower.last, x) <= 0) {
        lower.removeLast();
      }
      lower.add(x);
    }
    final upper = <List<double>>[];
    for (final x in p.reversed) {
      while (upper.length >= 2 && cross(upper[upper.length - 2], upper.last, x) <= 0) {
        upper.removeLast();
      }
      upper.add(x);
    }
    lower.removeLast();
    upper.removeLast();
    return [...lower, ...upper];
  }

  /// 볼록 다각형을 꼭짓점 4개로 줄인다. 한 변을 없앨 때 양옆 변을 연장해 만나는 점으로 바꾸어, 늘어나는 면적이 가장 작은 변부터 줄인다.
  static List<List<double>>? _fitFour(List<List<double>> hull) {
    var pts = List<List<double>>.of(hull);
    double signedArea(List<List<double>> v) {
      var a = 0.0;
      for (var i = 0; i < v.length; i++) {
        final j = (i + 1) % v.length;
        a += v[i][0] * v[j][1] - v[j][0] * v[i][1];
      }
      return a / 2;
    }

    final sgn = signedArea(pts) >= 0 ? 1.0 : -1.0;
    while (pts.length > 4) {
      final n = pts.length;
      var bestI = -1;
      var bestA = double.infinity;
      List<double>? bestX;
      for (var i = 0; i < n; i++) {
        final a = pts[(i - 1 + n) % n], b = pts[i], c = pts[(i + 1) % n], d = pts[(i + 2) % n];
        final x = _intersect(a, b, c, d);
        if (x == null) continue;
        final cr = (c[0] - b[0]) * (x[1] - b[1]) - (c[1] - b[1]) * (x[0] - b[0]);
        if (cr * sgn >= 0) continue; // 바깥쪽에서 만나야 한다
        final area = ((x[0] - b[0]) * (c[1] - b[1]) - (x[1] - b[1]) * (c[0] - b[0])).abs() / 2;
        if (area < bestA) {
          bestA = area;
          bestI = i;
          bestX = x;
        }
      }
      if (bestI < 0 || bestX == null) return null;
      final next = <List<double>>[];
      for (var k = 0; k < n; k++) {
        if (k == bestI) {
          next.add(bestX);
        } else if (k == (bestI + 1) % n) {
          continue;
        } else {
          next.add(pts[k]);
        }
      }
      pts = next;
    }
    return pts;
  }

  static List<double>? _intersect(List<double> p1, List<double> p2, List<double> p3, List<double> p4) {
    final den = (p1[0] - p2[0]) * (p3[1] - p4[1]) - (p1[1] - p2[1]) * (p3[0] - p4[0]);
    if (den.abs() < 1e-9) return null;
    final a = p1[0] * p2[1] - p1[1] * p2[0];
    final b = p3[0] * p4[1] - p3[1] * p4[0];
    return [
      (a * (p3[0] - p4[0]) - (p1[0] - p2[0]) * b) / den,
      (a * (p3[1] - p4[1]) - (p1[1] - p2[1]) * b) / den,
    ];
  }

  /// 라플라시안 분산 기반 선명도. 영역 안 여러 조각 중 가장 선명한 값을 쓴다(빈 여백 때문에 낮게 나오는 것 방지).
  /// [data] 는 한 줄이 [stride] 바이트, [pixelStep] 은 픽셀당 바이트 간격(Y 평면=1, BGRA=4), [offset] 은 채널 위치.
  static double sharpness(Uint8List data, int stride, int w, int h,
      {double x0 = 0, double y0 = 0, double x1 = 1, double y1 = 1, int pixelStep = 1, int offset = 0, int patch = 64}) {
    final px0 = (x0 * w).round().clamp(0, w - 1), px1 = (x1 * w).round().clamp(1, w);
    final py0 = (y0 * h).round().clamp(0, h - 1), py1 = (y1 * h).round().clamp(1, h);
    final cols = 4, rows = 4;
    var best = 0.0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final cx = px0 + ((px1 - px0) * (c + 0.5) / cols).round();
        final cy = py0 + ((py1 - py0) * (r + 0.5) / rows).round();
        final sx = (cx - patch ~/ 2).clamp(1, math.max(1, w - patch - 1)).toInt();
        final sy = (cy - patch ~/ 2).clamp(1, math.max(1, h - patch - 1)).toInt();
        var sum = 0.0, sum2 = 0.0;
        var n = 0;
        for (var y = sy; y < sy + patch && y < h - 1; y++) {
          for (var x = sx; x < sx + patch && x < w - 1; x++) {
            int v(int xx, int yy) => data[yy * stride + xx * pixelStep + offset];
            final lap = 4 * v(x, y) - v(x - 1, y) - v(x + 1, y) - v(x, y - 1) - v(x, y + 1);
            sum += lap;
            sum2 += lap * lap;
            n++;
          }
        }
        if (n == 0) continue;
        final mean = sum / n;
        final variance = sum2 / n - mean * mean;
        if (variance > best) best = variance;
      }
    }
    return best;
  }

  static Uint8List _boxBlur(Uint8List s, int w, int h) {
    final o = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0, n = 0;
        for (var dy = -1; dy <= 1; dy++) {
          final yy = y + dy;
          if (yy < 0 || yy >= h) continue;
          for (var dx = -1; dx <= 1; dx++) {
            final xx = x + dx;
            if (xx < 0 || xx >= w) continue;
            sum += s[yy * w + xx];
            n++;
          }
        }
        o[y * w + x] = sum ~/ n;
      }
    }
    return o;
  }

  static int _otsu(List<int> hist, int total) {
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0, maxVar = 0.0;
    var wB = 0, thr = 0;
    for (var t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB, mF = (sum - sumB) / wF;
      final v = wB.toDouble() * wF * (mB - mF) * (mB - mF);
      if (v > maxVar) {
        maxVar = v;
        thr = t;
      }
    }
    return thr;
  }
}
