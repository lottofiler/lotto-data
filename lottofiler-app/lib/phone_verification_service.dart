import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Firebase Phone Auth로 추천인 코드 발급 전 전화번호를 확인합니다.
/// Firebase Console의 테스트 전화번호도 이 흐름에서 사용할 수 있습니다.
class PhoneVerificationService {
  static const _otpLifetimeSeconds = 300;
  static const _resendCooldownSeconds = 60;
  static DateTime? _lastRequestAt;
  static bool _verificationInProgress = false;

  final FirebaseAuth auth;

  PhoneVerificationService({FirebaseAuth? auth}) : auth = auth ?? FirebaseAuth.instance;

  Future<bool> verifyCurrentUser(BuildContext context) async {
    if (_verificationInProgress) {
      _showMessage(context, '이미 인증을 진행 중입니다. 현재 창에서 완료해 주세요.');
      return false;
    }

    final lastRequestAt = _lastRequestAt;
    if (lastRequestAt != null) {
      final elapsed = DateTime.now().difference(lastRequestAt);
      if (elapsed.inSeconds < _resendCooldownSeconds) {
        final remaining = _resendCooldownSeconds - elapsed.inSeconds;
        _showMessage(context, '인증번호 재요청은 $remaining초 후에 가능합니다.');
        return false;
      }
    }

    final phoneNumber = await _requestPhoneNumber(context);
    if (phoneNumber == null || phoneNumber.isEmpty) return false;

    // 같은 Firebase 계정에 같은 전화번호가 이미 연결된 경우에는
    // linkWithCredential()을 다시 호출하지 않습니다. 재연결을 시도하면
    // Firebase가 provider-already-linked를 반환하므로, 기존 인증을 성공으로
    // 간주하고 추천인 코드 발급 단계로 진행합니다.
    if (_hasLinkedPhone(auth.currentUser, phoneNumber)) return true;

    _verificationInProgress = true;
    _lastRequestAt = DateTime.now();
    PhoneAuthCredential? credential;
    try {
      final verificationId = await _sendVerificationCode(phoneNumber);
      if (!context.mounted) return false;

      final smsCode = await _requestSmsCode(context);
      if (smsCode == null || smsCode.isEmpty) return false;

      credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      final user = auth.currentUser;
      if (user == null) {
        // 카카오·네이버 로그인은 앱 자체 회원키만 만들고 FirebaseAuth
        // currentUser를 만들지 않습니다. 이 경우 전화번호 인증을 Firebase
        // 계정 생성·로그인으로 사용한 뒤 추천인 프로필의 소셜 키와 연결합니다.
        await auth.signInWithCredential(credential);
      } else {
        await user.linkWithCredential(credential);
      }
      return true;
    } on FirebaseAuthException catch (error) {
      if (error.code == 'credential-already-in-use' && credential != null) {
        // SMS 인증이 이미 완료된 전화번호가 다른 Firebase 계정에 묶여
        // 있으면 현재 소셜 계정에 link할 수 없습니다. 방금 입력한 SMS가
        // 통과했으므로 해당 전화번호 계정으로 전환해 인증을 완료합니다.
        try {
          await auth.signInWithCredential(credential);
          return true;
        } on FirebaseAuthException catch (signInError) {
          if (context.mounted) {
            await _showError(
              context,
              '[${signInError.code}] ${signInError.message ?? '전화번호 계정으로 전환하지 못했습니다.'}',
            );
          }
          return false;
        }
      }
      if (error.code == 'provider-already-linked') {
        try {
          final user = auth.currentUser;
          if (user != null) await user.reload();
        } catch (_) {}
        if (_hasLinkedPhone(auth.currentUser, phoneNumber)) return true;
      }
      if (context.mounted) {
        await _showError(context, '[${error.code}] ${error.message ?? '휴대폰 인증에 실패했습니다.'}');
      }
      return false;
    } catch (error) {
      if (context.mounted) {
        await _showError(context, '휴대폰 인증에 실패했습니다.\n$error');
      }
      return false;
    } finally {
      _verificationInProgress = false;
    }
  }

  bool _hasLinkedPhone(User? user, String phoneNumber) {
    if (user == null) return false;
    final normalizedPhone = _canonicalPhone(phoneNumber);
    return user.providerData.any(
      (provider) =>
          provider.providerId == 'phone' &&
          _canonicalPhone(provider.phoneNumber) == normalizedPhone,
    );
  }

  String? _canonicalPhone(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    var normalized = value.replaceAll(RegExp(r'[\s()-]'), '');
    if (normalized.startsWith('0')) {
      normalized = '+82${normalized.substring(1)}';
    }
    return normalized;
  }

  Future<String> _sendVerificationCode(String phoneNumber) async {
    final completer = Completer<String>();
    await auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (_) {
        // 자동 인증은 테스트 번호와 실제 기기 환경에서 동작이 다를 수 있으므로
        // 동일한 인증번호 입력 흐름을 유지합니다.
      },
      verificationFailed: (error) {
        if (!completer.isCompleted) completer.completeError(error);
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    return completer.future;
  }

  Future<String?> _requestPhoneNumber(BuildContext context) async {
    final controller = TextEditingController();
    String? errorText;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('휴대폰 본인인증'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            autofocus: true,
            decoration: InputDecoration(
              labelText: '휴대폰 번호',
              hintText: '01012345678',
              helperText: '하이픈없이 번호만 입력하세요',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                final normalized = _normalizePhoneNumber(controller.text);
                if (normalized == null) {
                  setDialogState(() => errorText = '01012345678 형식으로 입력해 주세요.');
                  return;
                }
                Navigator.pop(dialogContext, normalized);
              },
              child: const Text('인증번호 받기'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  String? _normalizePhoneNumber(String raw) {
    var value = raw.replaceAll(RegExp(r'[\s()-]'), '');
    if (value.startsWith('0')) value = '+82${value.substring(1)}';
    if (!RegExp(r'^\+8210\d{8}$').hasMatch(value)) return null;
    return value;
  }

  Future<String?> _requestSmsCode(BuildContext context) async {
    final controller = TextEditingController();
    Timer? countdownTimer;
    var secondsRemaining = _otpLifetimeSeconds;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
            if (!dialogContext.mounted) return;
            if (secondsRemaining <= 1) {
              countdownTimer?.cancel();
              setDialogState(() => secondsRemaining = 0);
            } else {
              setDialogState(() => secondsRemaining--);
            }
          });
          final expired = secondsRemaining == 0;
          final minutes = secondsRemaining ~/ 60;
          final seconds = secondsRemaining % 60;
          return AlertDialog(
            title: const Text('인증번호 입력'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expired
                      ? '인증 시간이 만료되었습니다. 처음부터 다시 신청해 주세요.'
                      : '인증번호를 5분 이내에 입력하세요. (남은 시간: $minutes분 ${seconds.toString().padLeft(2, '0')}초)',
                  style: TextStyle(color: expired ? Colors.red : null, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  maxLength: 6,
                  enabled: !expired,
                  decoration: const InputDecoration(labelText: 'SMS 인증번호'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: expired
                    ? null
                    : () => Navigator.pop(dialogContext, controller.text.trim()),
                child: const Text('확인'),
              ),
            ],
          );
        },
      ),
    );
    countdownTimer?.cancel();
    controller.dispose();
    return result;
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showError(BuildContext context, String message) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('SMS 인증 실패'),
        content: SelectableText(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }
}
