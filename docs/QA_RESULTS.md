# QA 결과

PLAN.md 8절의 QA 케이스 실행 기록이다. 아직 실행하지 않은 케이스는 적지 않는다.

| 케이스 | 결과 | 날짜 | 빌드 | 환경 | 증거 |
| --- | --- | --- | --- | --- | --- |
| QA-ARCH-01 | 통과 | 2026-12-13 | `feat/task-1-skeleton` 작업 트리 | macOS 27.2, Swift 6.4.2 | `scripts/check-architecture.sh`가 `architecture check passed`, 종료 코드 0. `HouseApplication`에 `import RoomPlan`을 넣으면 종료 코드 1 |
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
| QA-EXP-01 | 통과 | 2026-12-13 | 같음 | macOS 27.2, Swift 6.4.2 | `testSVGWallLengthsMatchHouse` 통과. SVG에서 다시 읽은 벽 선 길이가 `FloorPlanModel`의 벽 구간과 1e-3 m 안에서 같고, 벽 좌표가 뒤집히지 않은 평면 좌표다 |
| QA-EXP-02 | 통과 | 2026-12-13 | 같음 | 같음 | `testDXFWallLengthsMatchHouseInMillimeters` 통과. 가장 긴 벽이 4200 mm, 가장 짧은 구간이 400 mm로 밀리미터 단위다 |
| QA-EXP-03 | 통과 | 2026-12-13 | 같음 | 같음 | `testDXFUsesOnlyDeclaredLayers` 통과. LAYER 표에 `WALL`, `DOOR`, `WINDOW`, `OPENING` 네 개가 있고 모든 개체가 그중 하나에 속하며 종류는 `LINE`, `ARC`뿐이다 |
| QA-EXP-04 | 통과 | 2026-12-13 | 같음 | 같음 | `testUnknownSwingDrawsNoArc` 통과. `swing`이 없는 문에는 SVG의 `door-swing`, `door-leaf`가 없고 DXF의 ARC도 없다. 보정이 있는 문 하나만 원호를 그리는 것은 `testKnownSwingDrawsOneArc`가 확인한다 |
| QA-EXP-05 | 통과 | 2026-12-13 | 같음 | 같음 | `testBundleFailsWholeWhenOneFormatFails` 통과. PNG 렌더링을 실패시키면 `ExportFormatError`가 PNG를 이름으로 담아 던져지고, 루트 아래에 임시 디렉터리나 ZIP이 남지 않는다 |
| QA-EXP-06 | 통과 | 2026-12-13 | 같음 | 같음 | `testReadmeCountsMatchHouse` 통과. README의 레벨 1, 벽 4, 문 2, 창문 1, 통로 0, 공간 1, 객체 1이 `House`와 같고, 가장 긴 벽의 길이와 문별 swing 유무도 같다 |
| QA-IX-08 | 통과 | 2026-12-13 | 참조 리더 커밋 | macOS 27.2, Python 3 | `scripts/check-interchange.sh`가 `tools/house2svg.py`의 출력과 앱의 `.plan.svg`를 0.001m 안에서 비교해 통과. 좌표 하나를 0.1m 바꾸면 종료 코드 1. 리더가 처음에는 창문 구간의 벽을 남겼고, 원인인 명세 5절 4번 문장을 고침 |
| QA-SCAN-04 | 통과 | 2026-12-13 | 앱 타깃 커밋 `f52ffdb` | iPhone 17 시뮬레이터, iOS 26.0 | `새 스캔`을 누르면 "이 기기에서는 스캔할 수 없습니다" 안내가 나오고 카메라 화면은 나오지 않음 |

QA-ARCH-01의 SwiftUI 규칙은 앱 타깃이 생긴 뒤 다시 확인한다. 지금은 패키지 안에 SwiftUI import가 없다는 것만 확인했다.

QA-IX-07은 아직 기록하지 않는다. 앱 코드를 보지 않은 판독자를 이 환경에서 띄울 수 없었다. 서브에이전트 인증이 만료되어 두 제공자 모두 실행 전에 실패했다. 대신 `SPEC.md` 7절의 예시 값이 `examples/one-room.house.json`과 같은지 확인했다.

QA-PLAN-05, QA-PLAN-06, QA-DOOR-04는 시뮬레이터나 실기기에서 사람이 확인하는 케이스이고 해당 화면이 아직 없으므로 기록하지 않는다. Task 4·5의 자동 케이스는 `swift test --package-path Packages/HouseKit`가 `HouseDomainTests` 19개와 `HouseApplicationTests` 15개를 모두 통과한 같은 빌드에서 확인했다.

Task 7 트리에서 QA-ARCH-01과 QA-ARCH-02를 다시 실행해 통과했다. `scripts/check-architecture.sh`는 종료 코드 0, `swift test --package-path Packages/HouseKit`는 시뮬레이터 없이 네 타깃 63개 테스트를 모두 통과했다. `HouseInfrastructure`가 `HouseExportFormats`를 import하는 것은 바깥 계층끼리의 의존이라 계층 규칙에 걸리지 않는다.

Task 7의 ZIP 방법은 PLAN.md 5.6의 추정대로 동작했다. `NSFileCoordinator`의 `forUploading` 옵션이 폴더를 ZIP으로 만들고, `testZipRoundTrip`이 `/usr/bin/unzip`으로 풀어 파일 목록과 내용이 같은지 확인한다. 압축 파일 안에 폴더 이름이 한 겹으로 남으므로 받는 쪽에서 폴더 하나로 풀린다.

QA-EXP-07부터 QA-EXP-12까지와 QA-AI-01, QA-AI-02, QA-IX-08은 사람이 Mac이나 기기에서 확인하거나 아직 만들지 않은 참조 리더가 필요하므로 기록하지 않는다. 공유 메뉴를 연결하는 화면 작업도 이번 범위가 아니다.
| QA-AI-01 | 통과 | 2026-12-13 | 결과 화면 커밋 `3d89168` | Claude Opus 새 에이전트, `house.json`과 `README.md`만 제공 | 질문: 공간 개수, 문 개수, 가장 긴 벽의 길이. 답: 2, 2, 4m. `house.json`과 일치. 판독자가 짚은 설명 부족은 README에 보강함 |
| QA-AI-02 | 통과 | 2026-12-14 | 벽 끝점 표시 커밋 | Claude Opus 새 에이전트, 시뮬레이터에서 내보낸 `plan.png`만 제공 | 질문: 문 개수, 가장 긴 벽의 대략적인 길이. 답: 2, 4.0m(축척 막대 389px = 2m, 벽 778px). `house.json`의 2, 4m와 일치. 앞선 두 번은 미통과였음. 첫 번째는 범례가 없어 문을 1로 답했고, 두 번째는 벽을 4m 또는 7m로 답함. 범례와 벽 끝점 표시를 넣은 뒤 통과 |
| QA-SCOPE-01 | 통과 | 2026-12-14 | 범례 추가 후 작업 트리 | `scripts/check-architecture.sh` | 문서 형식 선언, `fileImporter`, `onOpenURL`, 내보내기 형식 디코더 없음. `fileImporter`를 일부러 넣으면 exit 1 |
| QA-FREE-01 | 자동 부분만 통과 | 2026-12-14 | 범례 추가 후 작업 트리 | `scripts/check-architecture.sh` | StoreKit import와 네트워크 호출 없음. `import StoreKit`을 일부러 넣으면 exit 1. 비행기 모드 실기기 확인은 남음 |

## 시뮬레이터 사전 확인

아래는 QA 케이스의 통과 기록이 아니다. 해당 케이스는 실기기에서 실제 스캔으로 판정한다. 시뮬레이터에서 `-sampleScans` 실행 인자로 넣은 샘플 기록으로 화면 동작만 미리 확인했다. 2026-12-13, iPhone 17 시뮬레이터, iOS 26.0.

| 관련 케이스 | 확인한 것 |
| --- | --- |
| QA-PLAN-05 | 평면도에 벽, 창문, 통로, 문이 서로 다른 기호로 나온다. 벽 없는 문은 붉은 점선으로 나오고 다시 스캔하라는 안내가 뜬다 |
| QA-DOOR-04 | 문을 눌러 경첩과 방향을 고르면 원호가 생긴다. 앱을 종료하고 다시 열어도 같은 원호가 나온다 |
| QA-STORE-05 | 목록에 이름, 날짜, 방 개수, 부분 결과 표시가 나온다. 기록을 다시 열면 평면도가 같다 |
| QA-EXP-12 | `평면도` 공유가 `plan.svg`, `plan.dxf`, `plan.png`만 담은 폴더를 공유 시트에 올린다. SVG와 DXF에 지정한 문의 원호가 있고 DXF 좌표는 밀리미터다. PNG에 축척 막대가 있다 |
| QA-EXP-05 | 샘플 기록은 USDZ를 만들 수 없다. `전체 묶음`은 "USDZ 형식을 만들지 못했습니다. 아무 파일도 공유하지 않았습니다."를 보여 주고 공유 시트를 띄우지 않는다 |
| QA-EXP-11 | `plan.dxf`를 ezdxf로 읽었다. 오류 없이 열리고 레이어 WALL, DOOR, WINDOW, OPENING이 있다. 벽 조각 길이가 밀리미터 단위이고 `house.json`의 벽 길이와 맞는다. CAD 프로그램으로 여는 확인은 남음 |
| QA-EXP-10 | `plan.png`에 범례와 `whole bar = 2 m` 축척 막대가 있고 앱 평면도와 같은 모양이다 |
