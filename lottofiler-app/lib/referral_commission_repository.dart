import 'package:cloud_firestore/cloud_firestore.dart';

import 'referral_commission.dart';
import 'referral_profile_repository.dart';

const String referralCommissionsCollection = 'referral_commissions';

class ReferralCommissionSummary {
  final int pendingVerificationCount;
  final int pendingRefundHoldCount;
  final int confirmedCents;
  final int paidCents;
  final int excludedCount;

  const ReferralCommissionSummary({
    required this.pendingVerificationCount,
    required this.pendingRefundHoldCount,
    required this.confirmedCents,
    required this.paidCents,
    required this.excludedCount,
  });
}

/// 결제 토큰은 서버 검증 전까지 금액을 확정하지 않고 대기 상태로만 저장합니다.
/// 추천회원의 가입일로부터 3개월 이내에 발생한 모든 결제를 대상으로 합니다.
class ReferralCommissionRepository {
  final FirebaseFirestore firestore;

  ReferralCommissionRepository({FirebaseFirestore? firestore})
    : firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _commissions =>
      firestore.collection(referralCommissionsCollection);

  Future<bool> recordPurchaseForReferral({
    required String referredUserKey,
    required String productId,
    required String purchaseToken,
    required DateTime purchasedAt,
    String? verificationData,
  }) async {
    final normalizedUserKey = normalizeReferralUserKey(referredUserKey);
    final token = purchaseToken.trim();
    if (normalizedUserKey.isEmpty ||
        token.isEmpty ||
        productId.trim().isEmpty) {
      return false;
    }

    final profile = await ReferralProfileRepository().loadProfile(
      normalizedUserKey,
    );
    final referrerUserKey = profile?.referredByUserKey;
    if (profile == null || referrerUserKey == null || referrerUserKey.isEmpty) {
      return false;
    }

    final deadline = addCalendarMonths(profile.joinedAt, 3);
    if (purchasedAt.isBefore(profile.joinedAt) ||
        !purchasedAt.isBefore(deadline)) {
      return false;
    }

    final duplicate = await _commissions
        .where('purchaseToken', isEqualTo: token)
        .limit(1)
        .get();
    if (duplicate.docs.isNotEmpty) return false;

    await _commissions.add({
      'referrerUserKey': referrerUserKey,
      'referredUserKey': normalizedUserKey,
      'productId': productId.trim(),
      'purchaseToken': token,
      'verificationData': verificationData,
      'referredMemberJoinedAt': Timestamp.fromDate(profile.joinedAt),
      'purchasedAt': Timestamp.fromDate(purchasedAt),
      'customerPaidCents': null,
      'actualSettlementCents': null,
      'commissionRatePercent': 70,
      'commissionCents': 0,
      'refundHoldUntil': Timestamp.fromDate(
        purchasedAt.add(const Duration(days: 14)),
      ),
      'status': 'pendingVerification',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return true;
  }

  Future<ReferralCommissionSummary> loadSummary(String referrerUserKey) async {
    final normalizedUserKey = normalizeReferralUserKey(referrerUserKey);
    if (normalizedUserKey.isEmpty) {
      return const ReferralCommissionSummary(
        pendingVerificationCount: 0,
        pendingRefundHoldCount: 0,
        confirmedCents: 0,
        paidCents: 0,
        excludedCount: 0,
      );
    }
    final snapshot = await _commissions
        .where('referrerUserKey', isEqualTo: normalizedUserKey)
        .get();
    var pendingVerificationCount = 0;
    var pendingRefundHoldCount = 0;
    var confirmedCents = 0;
    var paidCents = 0;
    var excludedCount = 0;
    for (final document in snapshot.docs) {
      final data = document.data();
      final status = data['status']?.toString();
      final amount = data['commissionCents'] is num
          ? (data['commissionCents'] as num).toInt()
          : 0;
      switch (status) {
        case 'pendingVerification':
          pendingVerificationCount++;
          break;
        case 'pendingRefundHold':
          pendingRefundHoldCount++;
          break;
        case 'confirmed':
          confirmedCents += amount;
          break;
        case 'paid':
          paidCents += amount;
          break;
        case 'excluded':
          excludedCount++;
          break;
      }
    }
    return ReferralCommissionSummary(
      pendingVerificationCount: pendingVerificationCount,
      pendingRefundHoldCount: pendingRefundHoldCount,
      confirmedCents: confirmedCents,
      paidCents: paidCents,
      excludedCount: excludedCount,
    );
  }
}
