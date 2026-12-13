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

QA-ARCH-01의 SwiftUI 규칙은 앱 타깃이 생긴 뒤 다시 확인한다. 지금은 패키지 안에 SwiftUI import가 없다는 것만 확인했다.
