# QA 결과

PLAN.md 8절의 QA 케이스 실행 기록이다. 아직 실행하지 않은 케이스는 적지 않는다.

| 케이스 | 결과 | 날짜 | 빌드 | 환경 | 증거 |
| --- | --- | --- | --- | --- | --- |
| QA-ARCH-01 | 통과 | 2026-12-13 | `feat/task-1-skeleton` 작업 트리 | macOS 27.2, Swift 6.4.2 | `scripts/check-architecture.sh`가 `architecture check passed`, 종료 코드 0. `HouseApplication`에 `import RoomPlan`을 넣으면 종료 코드 1 |
| QA-ARCH-02 | 통과 | 2026-12-13 | 같음 | 같음 | `swift test --package-path Packages/HouseKit`가 시뮬레이터 없이 6개 테스트 통과 |
| QA-SCAN-01 | 통과 | 2026-12-13 | 같음 | 같음 | `testUnsupportedDeviceNeverStartsScanner` 통과 |
| QA-SCAN-02 | 통과 | 2026-12-13 | 같음 | 같음 | `testDeniedPermissionNeverStartsScanner` 통과 |
| QA-SCAN-03 | 통과 | 2026-12-13 | 같음 | 같음 | `testRepeatedFinishAddsRoomOnce` 통과 |
| QA-MERGE-01 | 통과 | 2026-12-13 | Task 2 커밋 | macOS 27.2, Swift 6.4.2 | `testTrackingLossBlocksUnalignedRoom` 통과 |
| QA-MERGE-02 | 통과 | 2026-12-13 | Task 2 커밋 | macOS 27.2, Swift 6.4.2 | `testFinishWaitsForLastRoom` 통과 |
| QA-MERGE-03 | 통과 | 2026-12-13 | Task 2 커밋 | macOS 27.2, Swift 6.4.2 | `testEmptyScanDoesNotMerge` 통과 |
| QA-MERGE-04 | 통과 | 2026-12-13 | Task 2 커밋 | macOS 27.2, Swift 6.4.2 | `testMergeFailureKeepsRooms` 통과 |
| QA-IX-01 | 통과 | 2026-12-13 | Task 3 작업 트리 | macOS 27.2, Swift 6.4.2, uv 0.13.15 | `scripts/check-interchange.sh`가 `interchange check passed`, 종료 코드 0 |
| QA-IX-02 | 통과 | 2026-12-13 | Task 3 작업 트리 | macOS 27.2, Swift 6.4.2 | `testEncodingIsDeterministic` 통과 |
| QA-IX-03 | 통과 | 2026-12-13 | Task 3 작업 트리 | macOS 27.2, Swift 6.4.2 | `testAxisConversionKeepsLengthsAndUp` 통과 |
| QA-IX-04 | 통과 | 2026-12-13 | Task 3 작업 트리 | macOS 27.2, Swift 6.4.2 | `testOpeningOffsetMatchesWallPosition` 통과. 예시 파일을 파이썬으로 다시 계산해도 `offset`과 `width`가 `start`, `end`와 1e-6 안에서 같다 |
| QA-IX-05 | 통과 | 2026-12-13 | Task 3 작업 트리 | macOS 27.2, Swift 6.4.2 | `testParentlessDoorHasNullWallId` 통과 |
| QA-IX-06 | 통과 | 2026-12-13 | Task 3 작업 트리 | macOS 27.2, Swift 6.4.2 | `testSwingIsNullWithoutOverride`, `testMergedSurfacesAppearOnce` 통과 |

QA-ARCH-01의 SwiftUI 규칙은 앱 타깃이 생긴 뒤 다시 확인한다. 지금은 패키지 안에 SwiftUI import가 없다는 것만 확인했다.

QA-IX-07은 아직 기록하지 않는다. 앱 코드를 보지 않은 판독자를 이 환경에서 띄울 수 없었다. 서브에이전트 인증이 만료되어 두 제공자 모두 실행 전에 실패했다. 대신 `SPEC.md` 7절의 예시 값이 `examples/one-room.house.json`과 같은지 확인했다.
