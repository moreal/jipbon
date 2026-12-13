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
| QA-PLAN-01 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testDoorGapMatchesWidth` 통과. 제외된 벽 구간이 0.90 m |
| QA-PLAN-02 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testRotatedWallGapStaysOnWall` 통과. 90도 회전한 벽에서 제외 구간의 양 끝이 벽 선 위에 있고 폭이 0.90 m |
| QA-PLAN-03 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testParentlessDoorDoesNotCutUnrelatedWall` 통과. 부모 벽이 없는 문이 놓인 북쪽 벽이 잘리지 않고 4.2 m로 남는다 |
| QA-PLAN-04 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testMergedSurfacesAreNotRepeatedPerRoom` 통과. 병합된 문 하나가 기호 하나이고 공유 벽의 제외 구간도 한 번만 생긴다 |
| QA-DOOR-01 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testOpenStateAloneCreatesNoSwingArc` 통과. 스캔 때 열려 있던 문에 보정이 없으면 `swing`이 `nil` |
| QA-DOOR-02 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testOverrideSurvivesViewportRotation` 통과. 일곱 개 회전 각도에서 스크린 좌표의 문짝이 시작→끝 방향에 대해 같은 쪽에 있고, 모델은 회전과 무관하게 같다 |
| QA-DOOR-03 | 통과 | 2026-12-13 | Task 4·5 작업 트리 | macOS 27.2, Swift 6.4.2 | `testOverrideLeavesRawCaptureUntouched` 통과. 보정 전후로 모든 방과 구조의 `RawCapture`가 같다 |
| QA-IX-07 | 통과 | 2026-12-13 | Task 3 커밋 `516281d` | 별도 에이전트(Opus), `SPEC.md`와 `two-rooms.house.json`만 열람 | 좌표 규칙, 벽 7개, 문 1개, 경첩 (4.2, 1.05), 열림 방향 (-1, 0)을 추측 없이 답함. 지적된 모호한 두 문장은 명세에서 고침 |
| QA-STORE-01 | 통과 | 2026-12-13 | Task 6 커밋 | macOS 27.2, Swift 6.4.2 | `testRoundTripPreservesGeometryAndOverrides` 통과 |
| QA-STORE-02 | 통과 | 2026-12-13 | Task 6 커밋 | macOS 27.2, Swift 6.4.2 | `testFailedWritePreservesPreviousRecord` 통과 |
| QA-STORE-03 | 통과 | 2026-12-13 | Task 6 커밋 | macOS 27.2, Swift 6.4.2 | `testCorruptRecordDoesNotHideOtherScans` 통과 |
| QA-STORE-04 | 통과 | 2026-12-13 | Task 6 커밋 | macOS 27.2, Swift 6.4.2 | `testEachFinishedRoomIsCheckpointed` 통과 |
| QA-SITE-01 | 통과 | 2026-12-13 | Task 9 커밋 | macOS 27.2, Node | `scripts/check-site.sh`가 `site check passed`, 종료 코드 0 |
| QA-SITE-02 | 통과 | 2026-12-13 | 같음 | 같음 | 같은 스크립트의 외부 요청 검사 통과 |
| QA-SITE-03 | 통과 | 2026-12-13 | 같음 | 같음 | 예제가 `walls: 4`, `doors: 2` 출력. 코드 블록과 예제 파일 일치 |
| QA-SITE-04 | 통과 | 2026-12-13 | 같음 | 앱 내장 브라우저, 1280px와 375px, 밝은 모드와 어두운 모드 | 네 조합 모두 가로 스크롤 없음. 구역 순서는 첫 화면, `use`, `download`, `integrate`, 바닥글. 콘솔 오류 없음 |

QA-ARCH-01의 SwiftUI 규칙은 앱 타깃이 생긴 뒤 다시 확인한다. 지금은 패키지 안에 SwiftUI import가 없다는 것만 확인했다.

QA-IX-07은 아직 기록하지 않는다. 앱 코드를 보지 않은 판독자를 이 환경에서 띄울 수 없었다. 서브에이전트 인증이 만료되어 두 제공자 모두 실행 전에 실패했다. 대신 `SPEC.md` 7절의 예시 값이 `examples/one-room.house.json`과 같은지 확인했다.

QA-PLAN-05, QA-PLAN-06, QA-DOOR-04는 시뮬레이터나 실기기에서 사람이 확인하는 케이스이고 해당 화면이 아직 없으므로 기록하지 않는다. Task 4·5의 자동 케이스는 `swift test --package-path Packages/HouseKit`가 `HouseDomainTests` 19개와 `HouseApplicationTests` 15개를 모두 통과한 같은 빌드에서 확인했다.
