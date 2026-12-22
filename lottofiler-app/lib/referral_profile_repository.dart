import 'package:cloud_firestore/cloud_firestore.dart';

const String referralProfilesCollection = 'referral_profiles';
const String referralIdentityHistoryCollection = 'referral_identity_history';

class ReferralProfile {
  final String userKey;
  final String referralCode;
  final String? referredByUserKey;
  final DateTime joinedAt;
  final DateTime? referredByLinkedAt;

  const ReferralProfile({
    required this.userKey,
    required this.referralCode,
    required this.referredByUserKey,
    required this.joinedAt,
    required this.referredByLinkedAt,
  });
}

class ReferralProfileRepository {
  final FirebaseFirestore firestore;

  ReferralProfileRepository({FirebaseFirestore? firestore})
    : firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _profiles =>
      firestore.collection(referralProfilesCollection);

  CollectionReference<Map<String, dynamic>> get _identityHistory =>
      firestore.collection(referralIdentityHistoryCollection);

  Future<ReferralProfile> ensureProfile({
    required String userKey,
    required DateTime joinedAt,
    String? enteredReferrerCode,
    bool issueReferralCode = true,
  }) => _withNetworkRetry(
    () => _ensureProfileOnce(
      userKey: userKey,
      joinedAt: joinedAt,
      enteredReferrerCode: enteredReferrerCode,
      issueReferralCode: issueReferralCode,
    ),
  );

  Future<ReferralProfile> _ensureProfileOnce({
    required String userKey,
    required DateTime joinedAt,
    String? enteredReferrerCode,
    bool issueReferralCode = true,
  }) async {
    final normalizedUserKey = normalizeReferralUserKey(userKey);
    if (normalizedUserKey.isEmpty) {
      throw ArgumentError('회원 식별자가 비어 있습니다.');
    }

    final profileRef = _profiles.doc(normalizedUserKey);
    final existing = await profileRef.get(
      const GetOptions(source: Source.server),
    );
    if (existing.exists && existing.data() != null) {
      var profile = _profileFromSnapshot(existing);
      if (issueReferralCode && profile.referralCode.isEmpty) {
        profile = ReferralProfile(
          userKey: profile.userKey,
          referralCode: referralCodeForUserKey(normalizedUserKey),
          referredByUserKey: profile.referredByUserKey,
          joinedAt: profile.joinedAt,
          referredByLinkedAt: profile.referredByLinkedAt,
        );
        await profileRef.set(_profileToMap(profile), SetOptions(merge: true));
      }
      await _preserveIdentityHistory(profile);
      return profile;
    }

    // 프로필이 삭제된 뒤 재가입해도 최초 가입일과 추천인 관계를 복원합니다.
    // 따라서 탈퇴 후 새 추천인 코드를 입력해 3개월을 다시 시작할 수 없습니다.
    final historySnapshot = await _identityHistory.doc(normalizedUserKey).get(
      const GetOptions(source: Source.server),
    );
    final history = historySnapshot.exists ? historySnapshot.data() : null;
    final historicalJoinedAt = _dateFromValue(history?['originalJoinedAt']);
    final historicalReferrer = history?['originalReferredByUserKey']
        ?.toString();
    final historicalLinkedAt = _dateFromValue(
      history?['originalReferredByLinkedAt'],
    );

    String? referredByUserKey = historicalReferrer;
    DateTime? linkedAt = historicalLinkedAt;
    if (history == null) {
      final normalizedCode = normalizeReferralCode(enteredReferrerCode);
      if (normalizedCode != null) {
        final referrerQuery = await _profiles
            .where('referralCode', isEqualTo: normalizedCode)
            .limit(1)
            .get(const GetOptions(source: Source.server));
        if (referrerQuery.docs.isNotEmpty &&
            referrerQuery.docs.first.id != normalizedUserKey) {
          referredByUserKey = referrerQuery.docs.first.id;
          linkedAt = DateTime.now();
        }
      }
    }

    final profile = ReferralProfile(
      userKey: normalizedUserKey,
      referralCode: issueReferralCode
          ? referralCodeForUserKey(normalizedUserKey)
          : '',
      referredByUserKey: referredByUserKey,
      joinedAt: historicalJoinedAt ?? joinedAt,
      referredByLinkedAt: linkedAt,
    );
    await profileRef.set(_profileToMap(profile));
    await _preserveIdentityHistory(profile);
    return profile;
  }

  Future<ReferralProfile> issueReferralCode({
    required String userKey,
    required DateTime joinedAt,
  }) async {
    return ensureProfile(
      userKey: userKey,
      joinedAt: joinedAt,
      issueReferralCode: true,
    );
  }

  Future<ReferralProfile?> loadProfile(String userKey) async {
    return _withNetworkRetry(() async {
      final normalizedUserKey = normalizeReferralUserKey(userKey);
      if (normalizedUserKey.isEmpty) return null;
      final snapshot = await _profiles.doc(normalizedUserKey).get(
        const GetOptions(source: Source.server),
      );
      if (!snapshot.exists || snapshot.data() == null) return null;
      return _profileFromSnapshot(snapshot);
    });
  }

  Future<int> countReferredMembers(String userKey) async {
    final normalizedUserKey = normalizeReferralUserKey(userKey);
    if (normalizedUserKey.isEmpty) return 0;
    final snapshot = await _profiles
        .where('referredByUserKey', isEqualTo: normalizedUserKey)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.length;
  }

  ReferralProfile _profileFromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data()!;
    final joinedAt = _dateFromValue(data['joinedAt']) ?? DateTime.now();
    return ReferralProfile(
      userKey: snapshot.id,
      referralCode:
          data['referralCode']?.toString() ??
          referralCodeForUserKey(snapshot.id),
      referredByUserKey: data['referredByUserKey']?.toString(),
      joinedAt: joinedAt,
      referredByLinkedAt: _dateFromValue(data['referredByLinkedAt']),
    );
  }

  Map<String, dynamic> _profileToMap(ReferralProfile profile) => {
    'userKey': profile.userKey,
    'referralCode': profile.referralCode,
    'referredByUserKey': profile.referredByUserKey,
    'joinedAt': Timestamp.fromDate(profile.joinedAt),
    'referredByLinkedAt': profile.referredByLinkedAt == null
        ? null
        : Timestamp.fromDate(profile.referredByLinkedAt!),
  };

  Future<void> _preserveIdentityHistory(ReferralProfile profile) async {
    final historyRef = _identityHistory.doc(profile.userKey);
    final existing = await historyRef.get(
      const GetOptions(source: Source.server),
    );
    if (existing.exists && existing.data() != null) return;
    await historyRef.set({
      'userKey': profile.userKey,
      'originalJoinedAt': Timestamp.fromDate(profile.joinedAt),
      'originalReferredByUserKey': profile.referredByUserKey,
      'originalReferredByLinkedAt': profile.referredByLinkedAt == null
          ? null
          : Timestamp.fromDate(profile.referredByLinkedAt!),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<T> _withNetworkRetry<T>(Future<T> Function() operation) async {
    // Firestore가 일시적으로 오프라인으로 전환되면 enableNetwork() 직후
    // 바로 요청할 때도 아직 연결이 복구되지 않아 같은 unavailable을
    // 반환할 수 있습니다. 짧은 간격으로 네트워크 활성화와 재요청을
    // 반복해 인증 직후의 연결 복구 시간을 확보합니다.
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        // 앱 시작 직후 또는 전화번호 계정 전환 직후에는 첫 get() 전에
        // Firestore 네트워크가 아직 활성화되지 않은 상태일 수 있습니다.
        // 매 시도 전에 명시적으로 네트워크를 켜서 첫 조회도 보호합니다.
        await firestore.enableNetwork();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return await operation();
      } on FirebaseException catch (error) {
        if (error.code != 'unavailable' || attempt == 3) rethrow;
        try {
          // 단순 enableNetwork()로 상태가 풀리지 않는 경우에는 SDK의
          // 오프라인 상태를 한 번 초기화한 뒤 다시 연결을 요청합니다.
          await firestore.disableNetwork();
          await firestore.enableNetwork();
        } catch (_) {
          // 다음 시도에서 다시 네트워크 활성화를 시도합니다.
        }
        await Future<void>.delayed(
          Duration(milliseconds: 800 * (1 << attempt)),
        );
      }
    }
    throw StateError('Firestore 네트워크 재시도 횟수를 초과했습니다.');
  }
}

String normalizeReferralUserKey(String value) =>
    value.trim().replaceAll(RegExp(r'[^A-Za-z0-9:_-]'), '').toUpperCase();

String? normalizeReferralCode(String? value) {
  final normalized = value?.trim().toUpperCase().replaceAll(
    RegExp(r'[^A-Z0-9]'),
    '',
  );
  if (normalized == null || normalized.isEmpty) return null;
  return normalized;
}

String referralCodeForUserKey(String userKey) {
  final normalized = normalizeReferralUserKey(userKey);
  final compact = normalized.replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final suffix = compact.length <= 10
      ? compact
      : compact.substring(compact.length - 10);
  return 'LF$suffix';
}

DateTime? _dateFromValue(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}
