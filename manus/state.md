# LottoFiler 현재 상태 (새 대화창은 rules.md와 함께 읽을 것)

최종 수정: 2026-12-25 14:10 KST

## AAB 전용 창
- **콘솔 제출 완료**: versionCode 106(2026-12-22 제출, 프로덕션 전체 출시 시점 변경, '검토 중 변경사항'에서 심사 통과, 2026-12-25 출시). 이전 버전 105.
- **제출한 AAB**: versionCode 106, 빌드·검증 완료
  - 파일: `/home/ubuntu/console-v106/v106-LottoFiler-console.aab` (72.4MB)
  - SHA-256: `fb8a45513afa66c3334b2cb4a7e4c78adfbf00d425ebb3a6ef8d5fd7ca1c5068`
  - 검증: 패키지 `lottofiler.app`, versionCode 106, 서명 키 `6571c8aa…72e3`, 번들 자산 정상(당첨번호 1255회, 점수 DB 산식 9, 2~1253회 1252건), 테스트 광고 대체 꺼짐
- **같은 소스의 검증 APK**: `/home/ubuntu/sideload-check-v105/v56-LottoFiler-verify.apk`
  - SHA-256: `d15dd218a907485d80a1c584ca30275a298298602a7719183b8b1c8837473957`
- **v106 출시됨** (2026-12-25 심사 통과, 스토어 다운로드 중).
- **v107 수정 진행 중** (조합 생성 로직 전수 점검 후 수정):
  - 점검 보고서: `/home/ubuntu/audit-v106/comb-generation-audit.md`
  - 수정: 양끝차합·추천합계 허용 합계를 화면 기준 하나로 통일, 캐시·엔진·안전망·최종 확정에 필수 규칙 재검사, 구간별 최대 2게임 배분, 조합구성 표시를 생성 기준으로 통일, TOP 3·점수 캐시 새 회차 반영, 미출현 경로·맞춤 진단·원장·설정 잠금 수정, 완화 단계와 최종 검사 일치, 4·5등 임계 문구, 입력 검증.
  - 검증 APK: `/home/ubuntu/sideload-check-v107/v107-LottoFiler-verify.apk` SHA-256 `5c0071303489aa10ad5620893edf384892618b366e18388cc302a28fdc371f0a` (테스트 광고 대체 켬)
  - **다음 할 일**: 사용자 기기 검증 승인 후 `_verifyTestAdFallback=false`로 AAB v107 빌드·검증·제출.
- **v106 이후 요청이 있으면** v106 기준으로 수정하고 versionCode는 107로 올린다(106은 이미 제출됨).

## 소스
- AAB용 소스: `/home/ubuntu/build-v105/store-app/lib/main.dart` (실질적으로 한 파일 앱)
- 검증 APK 원본 main.dart(테스트 광고 대체 켜짐): `/tmp/main.dart.verify_v56`
- 빌드: `/home/ubuntu/flutter/bin/flutter build appbundle --release` (또는 `build apk --release`)
- 정적 분석: `flutter analyze` 오류 0건 확인 후 빌드
- GitHub: lotto-data/lottofiler-app/ (v106)

## APK 전용 창
- 이 창에서는 APK 158·159를 다루지 않는다. APK 작업 상태는 APK 창에서 관리한다.

## 백업
- 암호화 키 백업: `/home/ubuntu/LottoFiler-key-backup-v106.zip` SHA-256 `0aa7bd61324a6c03a2216a5d626e055c1d02799457d364932df565af97a30bbd`
- 전체 백업: `/home/ubuntu/LottoFiler-full-backup-v106.zip` SHA-256 `620ca8343f9b310406f6a863647aa77d30e9b1084241f947a07fe9258ac04ad9` (키 묶음, AAB, v56 APK, 소스, 기록)
- 백업 비밀번호: `/home/ubuntu/.kbpw`
- 백업 해제본: `/home/ubuntu/lottofiler-backup-v106/`
- 빌드 이력과 해시: `/home/ubuntu/aab-chat-notes.md`

## 당첨번호
- GitHub `당첨번호.txt` 최신: 1255회 `1255 04 14 16 23 31 45 27`
- 매주 토요일 21:00 자동 추가. 수동으로 할 때는 `cd /tmp/ldata && git pull && python3 tools/update_lotto.py`
