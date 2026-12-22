import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/main.dart';

// 데이터: /home/ubuntu/band-analysis/rounds.json ([{round,numbers,bonus}])
const dataPath = '/home/ubuntu/band-analysis/rounds.json';
const outPath = '/home/ubuntu/band-analysis/dart_scores.json';

const staticNames = <String>[
  '홀짝 구성',
  '고저 구성',
  'AC값',
  'AC값 중복',
  '8주간 번호별 출현합계',
  '연번',
  '이월수',
  '동끝수',
  '구간 쏠림 제한',
  '합계',
  '조합구성',
  '8주간 첫출현 번호 개수',
  '양끝차',
  '양끝합',
];

String keyOf(String name, String detail) {
  switch (name) {
    case '동끝수':
      final count =
          RegExp(r'^(\d+(?:·\d+)*)동끝').firstMatch(detail)?.group(1);
      return '동끝범주:${count ?? '0'}';
    case '이월수':
      final c = RegExp(r'일치\s+(\d+)개').firstMatch(detail)?.group(1);
      return '이월수:${c ?? '0'}개';
    case '구간 쏠림 제한':
      final counts = RegExp(r'(?:^|\s)(\d+)개')
          .allMatches(detail)
          .map((m) => int.parse(m.group(1)!))
          .toList();
      return '최대구간:${counts.isEmpty ? 0 : counts.reduce(max)}';
    case '양끝차':
    case '양끝합':
      return RegExp(r'\d+').firstMatch(detail)?.group(0) ?? detail;
    case '합계':
      return RegExp(r'합계\s+(\d+)').firstMatch(detail)?.group(1) ?? detail;
    case '8주간 번호별 출현합계':
      return RegExp(r'출현합계\s+(\d+)').firstMatch(detail)?.group(1) ?? detail;
    case '8주간 첫출현 번호 개수':
      return RegExp(r'첫출현 번호\s+(\d+)').firstMatch(detail)?.group(1) ??
          detail;
    case '조합구성':
      final m = RegExp(r'조합구성\s+(\d+)').firstMatch(detail)?.group(1);
      return '조합구성 ${m ?? '?'}';
    default:
      return detail;
  }
}

String intervalBucket(int interval) {
  if (interval >= 999) return '이력없음';
  if (interval <= 5) return '1~5주';
  if (interval <= 10) return '6~10주';
  if (interval <= 20) return '11~20주';
  if (interval <= 30) return '21~30주';
  if (interval <= 40) return '31~40주';
  if (interval <= 50) return '41~50주';
  if (interval <= 63) return '51~63주';
  if (interval <= 100) return '64~100주';
  return '101주 이상';
}

int bandOf(int n) =>
    n <= 10 ? 0 : (n <= 20 ? 1 : (n <= 30 ? 2 : (n <= 40 ? 3 : 4)));

int hits(List<int> a, List<int> b) {
  final s = b.toSet();
  return a.where(s.contains).length;
}

void _move(Map<int, int> m, int from, int to) {
  if (from >= 0) {
    m[from] = (m[from] ?? 1) - 1;
    if (m[from] == 0) m.remove(from);
  }
  m[to] = (m[to] ?? 0) + 1;
}

String scoreKey(Map<String, int> freq, String key) {
  final v = freq[key];
  if (v == null) return '0';
  return '$v';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('historical rescoring', () async {
    final sw = Stopwatch()..start();
    final raw = jsonDecode(File(dataPath).readAsStringSync()) as List;
    final rounds = raw
        .map((r) => (r['numbers'] as List).map((e) => e as int).toList()
          ..sort())
        .toList();
    final roundNos = raw.map((r) => r['round'] as int).toList();
    final bonuses = raw.map((r) => r['bonus'] as int).toList();
    final n = rounds.length;
    const settings = RoundAnalysisSettings.defaults;

    // 정적 항목 키: 회차 j는 j 이전 이력 기준 1회만 계산
    final staticKeys = <int, Map<String, String>>{};
    for (var j = 0; j < n; j++) {
      final res = LottoRoundAnalysisEngine.analyzeRound(
        roundNumber: roundNos[j],
        numbers: rounds[j],
        bonus: bonuses[j],
        previousRounds: rounds.sublist(0, j),
        previousRound: j == 0 ? const <int>[] : rounds[j - 1],
        allRounds: rounds.sublist(0, j),
        settings: settings,
      );
      final m = <String, String>{};
      for (final item in res.applicableItems) {
        if (staticNames.contains(item.name)) {
          m[item.name] = keyOf(item.name, item.detail);
        }
      }
      staticKeys[j] = m;
    }
    print('static keys ${sw.elapsed}');

    final staticFreq = <String, Map<String, int>>{
      for (final s in staticNames) s: <String, int>{},
    };
    final cnt3 = List<int>.filled(n, 0); // 회차 j와 3개 일치한 다른 회차 수
    final fiveFreq = <int, int>{};
    final latest3 = List<int>.filled(n, -1);
    final latest3Count = List<int>.filled(n, 0);
    final lastOcc = List<int>.filled(46, -1);
    final depthM = List<int>.filled(n, -1);
    final depthFreq = <int, int>{};

    final out = <Map<String, dynamic>>[];
    final itemScoreSum = <String, num>{};
    for (var i = 0; i < n; i++) {
      if (i > 0) {
        // 회차 h = i-1 을 이력에 추가
        final h = i - 1;
        for (final name in staticNames) {
          final k = staticKeys[h]![name]!;
          final f = staticFreq[name]!;
          f[k] = (f[k] ?? 0) + 1;
        }
        for (var j = 0; j < h; j++) {
          if (hits(rounds[j], rounds[h]) == 3) {
            final old = cnt3[j];
            final oldL = latest3[j];
            cnt3[j] = old + 1;
            latest3[j] = h;
            latest3Count[h]++;
            if (oldL >= 0) latest3Count[oldL]--;
            _move(fiveFreq, old, old + 1);
          }
        }
        fiveFreq[cnt3[h]] = (fiveFreq[cnt3[h]] ?? 0) + 1;
        for (final num in rounds[h]) {
          lastOcc[num] = h;
        }
        depthM[h] = rounds[h].map((x) => lastOcc[x]).reduce(max);
        depthFreq[depthM[h]] = (depthFreq[depthM[h]] ?? 0) + 1;
        final touched = rounds[h].toSet();
        for (var j = 0; j < h; j++) {
          if (depthM[j] < h && rounds[j].any(touched.contains)) {
            depthFreq[depthM[j]] = (depthFreq[depthM[j]] ?? 1) - 1;
            if (depthFreq[depthM[j]] == 0) depthFreq.remove(depthM[j]);
            depthM[j] = h;
            depthFreq[h] = (depthFreq[h] ?? 0) + 1;
          }
        }
      }
      // 동적 항목 빈도 (과거이력, 간격, 깊이)
      final freq = <String, Map<String, int>>{};
      for (final s in staticNames) {
        freq[s] = staticFreq[s]!;
      }
      final five = <String, int>{
        for (final e in fiveFreq.entries) '$e.key': e.value,
      };
      final interval = <String, int>{};
      var noHist = latest3Count.fold<int>(0, (a, b) => a + b);
      noHist = i - noHist;
      var oldTotal = noHist;
      final oldest = max(0, i - 101);
      for (var k = i - 1; k >= 0; k--) {
        final count = latest3Count[k];
        if (k < oldest) {
          oldTotal += count;
          continue;
        }
        if (count == 0) continue;
        final b = intervalBucket(i - k);
        interval[b] = (interval[b] ?? 0) + count;
      }
      if (oldTotal > 0) interval['101주 이상'] = oldTotal;
      if (noHist > 0) interval['이력없음'] = noHist;
      final depth = <String, int>{
        for (final e in depthFreq.entries) '$e.key': e.value,
      };
      freq['과거이력'] = five;
      freq['간격'] = interval;
      freq['깊이'] = depth;

      // 현재 회차
      final cur = LottoRoundAnalysisEngine.analyzeRound(
        roundNumber: roundNos[i],
        numbers: rounds[i],
        bonus: bonuses[i],
        previousRounds: rounds.sublist(0, i),
        previousRound: i == 0 ? const <int>[] : rounds[i - 1],
        allRounds: rounds.sublist(0, i),
        settings: settings,
      );
      final currentKeys = <String, String>{
        for (final item in cur.applicableItems)
          if (item.name == '과거이력')
            item.name: '5등횟수:${cnt3[i]}'
          else if (item.name == '간격')
            item.name: '간격구간:${intervalBucket(latest3[i] < 0 ? 999 : i - latest3[i])}'
          else if (item.name == '깊이')
            item.name:
                '${rounds[i].map((x) => lastOcc[x]).reduce(max) < 0 ? 999 : i - rounds[i].map((x) => lastOcc[x]).reduce(max)}'
          else if (staticNames.contains(item.name))
            item.name: staticKeys[i]![item.name]!
          else
            item.name: keyOf(item.name, item.detail),
      };
      final itemScores = <String, int>{};
      final itemKeys = <String, String>{};
      for (final item in cur.applicableItems) {
        final key = currentKeys[item.name]!;
        final f = freq[item.name] ?? const <String, int>{};
        final maxF = f.values.isEmpty ? 0 : f.values.reduce(max);
        final c = f[key] ?? 0;
        final s = maxF <= 0 ? 0 : (c * 100 / maxF).round();
        itemScores[item.name] = s;
        itemKeys[item.name] = key;
        itemScoreSum[item.name] = (itemScoreSum[item.name] ?? 0) + s;
      }
      final scored = cur.applicableItems.where((e) => e.countsTowardAnalysis);
      final oldScore = scored.isEmpty
          ? 0
          : (itemScores.values.fold<int>(0, (a, b) => a + b) /
                  scored.length)
              .round();
      // 18번째 항목: 공 색 구간구성
      final c = [0, 0, 0, 0, 0];
      for (final x in rounds[i]) {
        c[bandOf(x)]++;
      }
      out.add(<String, dynamic>{
        'round': roundNos[i],
        'oldScore': oldScore,
        'itemScores': itemScores,
        'itemKeys': itemKeys,
        'comp': c,
        'items': scored.length,
      });
      if (i % 100 == 0) {
        print('round $i ${sw.elapsed}');
      }
    }
    File(outPath).writeAsStringSync(jsonEncode(out));
    print('done ${sw.elapsed}');
  }, timeout: const Timeout(Duration(minutes: 60)));
}
