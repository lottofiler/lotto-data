import 'dart:math';

class BoundaryPair {
  const BoundaryPair({
    required this.min,
    required this.max,
    this.expectedRound = double.maxFinite,
    this.count = 0,
  });

  final int min;
  final int max;
  final double expectedRound;
  final int count;
}

class Candidate {
  Candidate({required this.numbers, required this.pairKey});

  final List<int> numbers;
  final String pairKey;
}

/// 사용자별로 후보 바구니를 순환 선택하는 통계추천 엔진입니다.
/// 이미 생성한 조합과 시작·끝 pair 반복을 피하면서 각 바구니를 균등하게
/// 사용합니다. 후보가 부족한 경우에는 남은 바구니에서 안전하게 보충합니다.
class StatisticalBasketEngine {
  StatisticalBasketEngine({
    required this.sumRangeStarts,
    required this.boundaryPairs,
  });

  final List<int> sumRangeStarts;
  final List<BoundaryPair> boundaryPairs;

  List<List<int>> selectFromCandidateBaskets({
    required List<List<Candidate>> finalBaskets,
    required String userKey,
    required Set<String> usedCombinationKeys,
    required int gameCount,
    required int generationSequence,
  }) {
    if (gameCount <= 0 || finalBaskets.isEmpty) return <List<int>>[];
    final selected = <List<int>>[];
    final selectedKeys = <String>{};
    final usedPairs = <String>{};
    final start = _stableOffset(userKey, generationSequence, finalBaskets.length);
    final orderedBaskets = List<int>.generate(
      finalBaskets.length,
      (index) => (index + start) % finalBaskets.length,
    );
    final cursors = List<int>.filled(finalBaskets.length, 0);

    bool addFrom(int basketIndex, {bool requireNewPair = true}) {
      final basket = finalBaskets[basketIndex];
      while (cursors[basketIndex] < basket.length) {
        final candidate = basket[cursors[basketIndex]++];
        final numbers = List<int>.from(candidate.numbers)..sort();
        final key = numbers.join(',');
        if (usedCombinationKeys.contains(key) || !selectedKeys.add(key)) {
          continue;
        }
        if (requireNewPair && usedPairs.contains(candidate.pairKey)) {
          selectedKeys.remove(key);
          continue;
        }
        usedPairs.add(candidate.pairKey);
        selected.add(numbers);
        return true;
      }
      return false;
    }

    var progress = true;
    while (selected.length < gameCount && progress) {
      progress = false;
      for (final basketIndex in orderedBaskets) {
        if (selected.length >= gameCount) break;
        if (addFrom(basketIndex)) progress = true;
      }
    }
    if (selected.length < gameCount) {
      for (final basketIndex in orderedBaskets) {
        if (selected.length >= gameCount) break;
        while (addFrom(basketIndex, requireNewPair: false)) {
          if (selected.length >= gameCount) break;
        }
      }
    }
    return selected;
  }

  int _stableOffset(String key, int sequence, int length) {
    if (length <= 1) return 0;
    var hash = 17;
    for (final codeUnit in key.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    return (hash + sequence) % length;
  }
}
