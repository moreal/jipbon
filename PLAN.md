# 집 구조 스캔 앱 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** LiDAR가 있는 iPhone으로 집의 구조를 스캔하고, 결과를 확인·저장한 뒤 데스크탑, 다른 프로그램, AI로 넘길 수 있는 단순한 무료 앱을 만든다.

**Architecture:** Apple RoomPlan의 기본 스캔 화면과 공간 인식을 사용한다. 같은 좌표계에서 순차적으로 스캔한 방들을 하나의 구조로 병합하고, 구조 데이터와 사용자의 문 표기 보정을 분리해 기기에 저장한다. Clean Architecture로 계층을 나눈다. RoomPlan 타입은 Infrastructure 계층 밖으로 나가지 않는다. Domain 계층의 집 모델 `House` 하나에서 화면의 2D 평면도, 교환 문서 `house.json`, 모든 내보내기 파일이 나온다. 3D 미리보기는 RoomPlan이 만든 USDZ를 쓴다. 앱은 스캐너다. 밖에서 만든 파일을 앱으로 가져오지 않는다.

**Tech Stack:** Swift, SwiftUI, RoomPlan, ARKit, Quick Look, ModelIO, Foundation 파일 저장. 권장 최소 버전은 iOS 17이며, 실제 스캔에는 LiDAR 지원 기기가 필요하다. [S1][S2][S7][S9]

**Spec:** 이 문서의 「1. 대화에서 정리한 요구사항」과 「2. 첫 버전의 범위」를 제품 명세로 사용한다. 별도 명세 파일은 없다.

**작성일:** 2026-12-13, Asia/Seoul

**상태:** 개발 계획 초안. 앱 코드 작성, 빌드, 실기기 검증은 아직 진행하지 않았다. 아래 경로·인터페이스는 앞으로 생성할 프로젝트에 대한 제안이다.

## Global Constraints

- 사용자가 정한 제품 방향은 **무료 제공**, **집 구조 스캔**, **기능을 작게 시작하기**다.
- 첫 구현의 권장 기준은 **iOS 17 이상, LiDAR 탑재 iPhone 우선**이다. 모델명 목록 대신 `RoomCaptureSession.isSupported`로 스캔 지원 여부를 확인한다. [S2]
- 방 하나를 스캔하는 기술 검증만으로 집 전체 스캔 목표를 완료했다고 판단하지 않는다.
- 여러 방은 같은 AR 좌표계에서 수집한다. 좌표계가 다른 스캔을 검증 없이 합치지 않는다. [S3]
- `door(isOpen:)`의 열림 상태를 경첩 위치·문짝 회전 방향으로 해석하지 않는다. [S4][S5]
- RoomPlan이 반환한 구조 데이터는 보존하고, 사용자 보정은 별도의 앱 데이터로 저장한다.
- 앱 표시용 벽 선 두께를 실제 벽체 두께의 측정값으로 제시하지 않는다.
- 정확도는 실기기로 검증한다. 보장되지 않은 오차 수치나 모든 문 자동 인식을 약속하지 않는다.
- `HomePlan`과 `집본/Jipbon`은 이름 후보이며 확정된 브랜드가 아니다.
- 교환 문서는 앱 밖으로 나가는 공개 형식이다. RoomPlan의 타입, 변환 행렬, Codable 출력 구조를 교환 문서에 그대로 싣지 않는다.
- 교환 문서는 기기에 저장한 구조 데이터와 문 보정에서 매번 다시 만든다. 교환 문서를 저장의 원본으로 쓰지 않는다.
- 모든 내보내기 파일은 같은 교환 문서에서 만든다. 형식마다 RoomPlan 데이터를 따로 해석하지 않는다.
- Apple 문서는 `Surface.dimensions`의 축 순서와 RoomPlan 좌표계의 축 방향을 명시하지 않는다. Task 1의 실기기 데이터로 확인한 뒤 테스트 fixture로 고정한다. [S4][S14]
- 앱은 스캐너다. 밖에서 만들거나 고친 파일을 앱으로 가져오는 기능을 만들지 않는다.
- Clean Architecture의 의존 규칙을 지킨다. 계층과 규칙은 5.0에 있다.
- 완료 여부는 8절의 QA 케이스로 판정한다.
- 교환 형식은 웹 꾸미기 환경의 내부 저장 형식과 별개다. 웹 꾸미기 환경은 교환 문서를 읽는 프로그램 중 하나이며 이 계획의 구현 범위가 아니다.

## Review Focus

| 실패 조건 | 기대 동작 | 검증 담당 |
| --- | --- | --- |
| LiDAR 미지원 또는 카메라 권한 거부 | 스캔을 시작하지 않고 이유와 다음 행동을 안내 | Task 1 |
| 방 이동 중 추적 손실·앱 중단 | 이전 방과 정렬이 확인되지 않은 새 방을 합치지 않음 | Task 2 |
| 회전된 문, 부모 벽 정보 누락, 양쪽 방에서 본 같은 문 | 변환 행렬을 적용하고 잘못된 벽 연결·중복 표시를 방지 | Task 3, Task 4 |
| 열림 상태만 있고 경첩·방향 정보가 없음 | 확정되지 않은 원호를 그리지 않음 | Task 5 |
| 저장 실패·손상된 기록 | 기존 정상 기록을 유지하고 성공으로 표시하지 않음 | Task 6 |
| 좌표축·단위 변환 오류로 내보낸 파일이 뒤집히거나 축척이 틀림 | 교환 문서, SVG, DXF, OBJ에서 같은 벽 길이와 같은 방향이 나옴 | Task 3, Task 7 |
| 앱 없이 교환 문서만 받은 프로그램 | 명세와 JSON Schema만으로 평면도를 다시 그릴 수 있음 | Task 7 |
| 내보내기 중 일부 파일 생성 실패 | 불완전한 묶음을 공유하지 않고 실패한 형식을 알림 | Task 7 |

---

## 1. 대화에서 정리한 요구사항

### 1.1 사용자가 명시한 방향

- iOS 기기의 LiDAR를 활용해 **집안 구조를 스캔**하고 싶다.
- 기존 앱에 유료 기능이 있으므로 **무료 앱**으로 만들어보고 싶다.
- 처음에는 **그 기능만 하는 작은 앱**으로 시작한다.
- 문과 같은 건축 요소가 평면도에 어떻게 반영되는지 고려한다.
- 지금 요청한 산출물은 이 계획 문서다.
- **Clean Architecture**로 만든다.
- iPhone을 **스캐너처럼** 쓰는 것이 목표다. 데스크탑에서 앱으로 가져오는 일은 없다.
- 요구사항에 맞는 **QA 테스트 케이스를 미리** 만들고, 그것이 충족되면 작업이 완료된 것으로 본다.
- Apple 풍의 단순한 **한 페이지 랜딩 페이지**를 만든다. 다른 서비스가 파일을 바로 받아가는 방법, 다운로드 방법, 사용 방법을 담는다. GitHub 링크와 아이콘이 있어야 한다.
- 스캔하고 설정한 집을 **다른 곳으로 넘길 수 있어야** 한다. 데스크탑으로 쉽게 옮길 수 있어야 한다.
- 다른 프로그램도 쓸 수 있도록 **교환 프로토콜을 문서로 작성**한다. 이 프로토콜은 웹에서 실제로 꾸미는 환경과 별개다.
- 또는 **보통의 3D 파일과 도면 파일**로 내보내서 AI에게 넘길 수 있어야 한다.

### 1.2 구현을 위한 권장 기본안

다음 항목은 사용자가 세부 사양까지 확정한 내용이 아니라, 대화의 목표를 구현하기 위한 기본안이다.

- 한 번의 연속 스캔에서 같은 층의 여러 방을 수집한다.
- 결과를 3D로 확인하고, 벽·문·창문·개구부 중심의 기본 2D 평면도를 함께 제공한다.
- 기기에 저장하고 다시 연다.
- 교환 문서 `house.json`, 3D 파일 USDZ·OBJ, 도면 파일 SVG·DXF·PNG를 내보낸다. 전부를 ZIP 하나로 묶어 공유 시트로 보낼 수 있게 한다.
- ZIP 안에 AI와 사람이 읽을 `README.md`를 넣는다. 파일 구성, 좌표 규칙, 방과 문의 요약을 적는다.
- 앱은 내보내기만 한다. 교환 문서를 읽는 코드를 앱에 두지 않는다.
- 핵심 기능에 스캔 횟수에 따른 유료 제한을 두지 않는 방향으로 설계한다.
- 로그인·서버 동기화 없이 로컬 저장으로 시작한다.
- 문 방향 보정은 작은 선택 기능으로 제공한다. 설정하지 않아도 스캔·저장을 완료할 수 있다.

### 1.3 이름

- `HomePlan`: 사용자가 제안한 후보. 같은 이름으로 LiDAR 방 스캔 기능을 제공하는 앱이 확인되어 출시명은 다시 검토한다. 이는 이름 사용에 관한 법적 판단이 아니라 검색·사용자 혼동을 고려한 제품 판단이다. [S8]
- `집본 / Jipbon`: 대화 중 제안된 대안. 사용자가 채택한 이름이 아니며 사용 가능 여부도 확정하지 않았다.
- 이 문서에서는 제품을 **집 구조 스캔 앱**, 코드 프로젝트의 임시 이름을 **HouseScan**으로 부른다. 내부 이름은 출시 브랜드를 뜻하지 않는다.

## 2. 첫 버전의 범위

### 2.1 포함할 기능

| 기능 | 첫 버전의 동작 | 완료 기준 |
| --- | --- | --- |
| 지원 여부 확인 | LiDAR 지원과 카메라 권한 확인 | 미지원·권한 거부 상태에서 빈 스캔 화면이 나타나지 않음 |
| 방 스캔 | RoomPlan 기본 스캔 UI와 안내 활용 | 방의 구조 데이터를 획득하고 후처리 결과를 받을 수 있음 |
| 여러 방 연결 | 다음 방을 이어서 스캔하고 구조 병합 | 인접한 두 방 이상을 실제 상대 위치로 확인할 수 있음 |
| 3D 확인 | USDZ를 Quick Look으로 미리보기 | 저장한 결과를 회전·확대해 확인할 수 있음 |
| 기본 2D 평면도 | 벽, 문, 창문, 개구부를 위에서 본 형태로 표시 | 문 구간이 막힌 벽으로 표시되지 않으며 축척을 유지함 |
| 최소 문 보정 | 감지된 문에 경첩·열림 방향을 선택적으로 지정 | 보정을 저장하고 다시 열어도 동일하게 표시됨 |
| 기록 관리 | 이름과 생성일이 있는 스캔 목록, 다시 열기·삭제 | 앱 재실행 후에도 기록과 결과가 유지됨 |
| 교환 문서 | 명세가 있는 `house.json` 생성 | 앱 코드 없이 명세만 보고 만든 참조 리더가 같은 평면도를 그림 |
| 3D 내보내기 | USDZ와 OBJ | macOS Quick Look과 Blender에서 열리고 축척과 위 방향이 맞음 |
| 도면 내보내기 | SVG, DXF, PNG | 브라우저와 CAD 뷰어에서 열리고 벽 길이가 교환 문서와 일치함 |
| 묶음 공유 | 전체를 ZIP 하나로 만들어 공유 시트로 전달 | AirDrop이나 파일 앱으로 Mac에 옮겨 압축을 풀고 각 파일을 열 수 있음 |

RoomPlan은 인식과 구조 데이터를 제공한다. 완성된 2D 도면 화면과 앱의 저장·관리 흐름은 직접 구현한다. [S1][S4]

### 2.2 후속 버전 후보

- 벽 길이·면적의 상세 주석, PDF 출력.
- glTF(GLB) 출력, IFC 출력.
- 놓친 문 직접 추가, 잘못 인식된 문·개구부의 분류 수정.
- 미닫이·양개문 등 다양한 문 종류와 기호.
- 벽 자체의 위치·길이를 수정하는 도면 편집.
- 앱 종료 후 다른 날 이어 스캔하기, 별도로 수집한 스캔 정렬, 여러 층 관리.
- 가구 배치, 인테리어 시뮬레이션, 자재 계산, 사진 질감 복원.
- 계정, 클라우드 백업·동기화, 협업.

누락된 문은 첫 버전에서 해당 구간을 다시 스캔하도록 안내한다. 수동 추가 기능을 구현하지 않은 상태에서 모든 오류를 편집으로 해결할 수 있다고 안내하지 않는다.

## 3. 사용자 흐름

화면은 세 종류로 구성한다.

| 화면 | 주 행동 | 표시할 상태 |
| --- | --- | --- |
| 내 스캔 | 새 스캔 시작, 기존 기록 열기, 삭제 | 빈 목록, 저장된 기록, 읽기 오류 |
| 스캔 | 방 스캔, 다음 방, 전체 완료, 취소 | 안내, 처리 중, 추적 중단, 완료된 방 수 |
| 결과 | 2D 확인, 3D 미리보기, 문 방향 설정, 이름·저장·공유 | 저장 여부, 보정 여부, 내보내기 결과 |

기본 흐름:

1. 사용자가 새 스캔을 시작한다.
2. 지원 기기와 카메라 권한을 확인한다.
3. 첫 방을 스캔한다.
4. `다음 방`을 누르면 현재 방을 후처리하고, AR 위치 추적을 이어간 상태로 다음 방을 스캔한다.
5. `전체 완료`를 누르면 모든 완료된 방을 병합한다.
6. 2D 결과와 3D 미리보기를 확인한다. 문 방향 설정은 선택 사항이다.
7. 이름을 정해 저장하거나 파일로 공유한다.

권장 버튼 문구는 `새 스캔`, `다음 방`, `전체 완료`, `저장`, `공유`로 통일한다. 내부 API 명칭이나 좌표계 용어를 일반 사용자 화면에 노출하지 않는다.

## 4. 문과 건축 요소를 평면도에 표시하는 방법

### 4.1 자동 데이터와 사용자 보정

| 정보 | 출처 | 사용 방식 |
| --- | --- | --- |
| 벽·문·창문·개구부 분류 | RoomPlan의 surface category와 각 배열 | 종류에 맞는 2D 기호 선택 |
| 위치와 방향 | `Surface.transform` | 로컬 기하를 공간 좌표로 변환 |
| 크기 | `Surface.dimensions` | 문 폭과 구간 계산 |
| 부모 면 식별자 | `Surface.parentIdentifier` | 값이 있으면 부모 벽 연결에 활용 |
| 스캔 중 열린 상태 | `.door(isOpen: Bool)` | 인식 당시 상태로 보관 |
| 경첩 위치와 문이 회전하는 방향 | 사용자의 선택적 보정 | 문짝과 원호 생성 |

`parentIdentifier`는 iOS 17부터 제공되는 Optional 값이다. 모든 문에서 부모 벽을 반드시 찾을 수 있다고 가정하지 않는다. [S4][S5][S6]

공개된 기본 surface/door API에는 문 경첩의 좌우, 안팎 개폐 방향, 미닫이 유형을 직접 나타내는 필드가 없다. `isOpen`만으로 이 값을 만들어내지 않는다. 이는 공개 API의 필드 구성에 근거한 구현 판단이다. [S4][S5]

### 4.2 2D 렌더링 규칙

1. 병합된 `CapturedStructure`의 상위 `walls`, `doors`, `windows`, `openings`를 사용한다. 각 방의 배열을 단순히 이어 붙여 공유 벽과 문을 이중으로 그리지 않는다. [S9]
2. 각 면의 로컬 형상에 전체 `transform`을 적용한 후, 수평면으로 투영한다. 중심 위치만 사용하고 회전을 무시하지 않는다.
3. 문이 속한 벽을 찾고, 문이 차지하는 구간만 벽 선에서 제외한다.
4. 아직 방향을 지정하지 않은 문은 문 위치를 알 수 있는 중립적인 기호로 표시한다.
5. 사용자가 여닫이 방향을 지정한 문에는 문짝과 회전 원호를 추가한다.
6. 문 없는 개구부는 통로로, 창문은 별도 창문 기호로 표시한다. 열린 문을 곧바로 문 없는 개구부로 취급하지 않는다.
7. 부모 벽을 찾지 못한 문은 임의의 벽에 붙여 구멍을 만들지 않는다. 인식 위치에 독립된 표시를 남기고 재스캔이 필요한 항목으로 다룬다.
8. 화면 축척과 회전은 전체 평면도에 일관되게 적용한다. 벽 선 두께는 화면 표현 규칙으로 취급한다.

**설명용 예시:** 벽을 따라 폭 0.90m의 문이 인식되면 해당 구간을 비운다. 경첩과 방향이 미지정이면 원호를 생략한다. 사용자가 방향을 확인한 뒤에만 원호를 추가한다. 0.90m는 구현 검증용 예시이며 실제 집의 측정값이나 인식 정확도를 뜻하지 않는다.

### 4.3 보정 데이터 규칙

- 보정은 RoomPlan 원본의 문 식별자와 연결한다.
- 문 양 끝점의 순서와 표면 기준 방향을 보존해, 화면을 회전해도 경첩과 열림 방향이 뒤집히지 않게 한다.
- 사용자가 화면에서 지정한 방향을 내부 좌표 기준으로 저장한다. 단순한 화면상의 왼쪽·오른쪽 문자열만 저장하지 않는다.
- 첫 버전의 보정은 **2D 문 기호**에 적용한다. USDZ는 RoomPlan이 생성한 3D 구조 결과이며, 수동 문 기호 보정이 3D 문 애니메이션으로 반영된다고 안내하지 않는다.
- 교환 문서에는 보정을 문의 `swing` 필드로 넣고 출처를 `user`로 표시한다. 보정이 없는 문은 `swing`을 `null`로 둔다.
- SVG, DXF, PNG의 문 기호는 화면의 2D 평면도와 같은 규칙을 따른다.

## 5. 기술 설계

### 5.0 계층과 의존 규칙

Clean Architecture를 따른다. 의존은 바깥 계층에서 안쪽 계층으로만 향한다. 계층은 로컬 Swift 패키지 `Packages/HouseKit`의 타깃으로 나눈다. 타깃 의존 선언이 계층 사이의 규칙을 컴파일 시점에 강제한다.

| 계층 | 타깃 | 담는 것 | import할 수 있는 것 |
| --- | --- | --- | --- |
| Domain | `HouseDomain` | 엔티티와 순수 규칙. `ScannedScene`, `DoorOverride`, `ScanRecord`, `House`, `FloorPlanModel`, `HouseBuilder`, `FloorPlanProjector` | Foundation, simd |
| Application | `HouseApplication` | 유스케이스와 포트(프로토콜). `ScanSession`, `SaveScan`, `ListScans`, `LoadScan`, `DeleteScan`, `SetDoorSwing`, `MakeFloorPlan`, `ExportScan` | `HouseDomain` |
| Interface adapters | `HouseExportFormats` | `House`와 `FloorPlanModel`을 파일 내용으로 바꾸는 순수 작성기. `house.json`, SVG, DXF, README | `HouseDomain` |
| Infrastructure | `HouseInfrastructure` | 포트의 구현. RoomPlan 스캐너, 파일 저장소, USDZ 생성, PNG 렌더링, ZIP, 작성기 연결 | `HouseApplication`, `HouseDomain`, `HouseExportFormats`, Apple 프레임워크 |
| Presentation과 조립 | 앱 타깃 `HouseScan` | SwiftUI 화면, 뷰 모델, 의존성 조립 | 전부 |

규칙.

- `HouseDomain`과 `HouseApplication`은 RoomPlan, ARKit, ModelIO, UIKit, SwiftUI를 import하지 않는다. simd는 수학 라이브러리이므로 Domain에서 허용한다.
- RoomPlan을 import하는 코드는 `HouseInfrastructure`에만 있다.
- 유스케이스는 포트만 안다. 구현체는 앱 타깃의 조립 코드가 주입한다.
- 뷰는 뷰 모델만 알고, 뷰 모델은 유스케이스만 안다. 뷰 모델은 저장소나 스캐너 구현체를 직접 부르지 않는다.
- 교환 문서 `house.json`의 필드 이름과 버전은 `HouseExportFormats`의 `HouseJSONWriter`가 소유한다. 도메인 타입 `House`의 이름을 바꿔도 교환 문서는 바뀌지 않는다.
- 타깃 의존으로 막을 수 없는 프레임워크 import는 `scripts/check-architecture.sh`가 검사한다.

포트는 `HouseApplication`에 둔다.

| 포트 | 역할 | 구현체 (`HouseInfrastructure`) |
| --- | --- | --- |
| `RoomScanning` | 지원 여부, 스캔 시작, 방 종료, 병합, 추적 상태 이벤트 | `RoomPlanScanner` |
| `CameraPermission` | 카메라 권한 조회와 요청 | `AVCameraPermission` |
| `ScanRepository` | 기록 목록, 저장, 읽기, 삭제 | `FileScanRepository` |
| `ModelExporting` | 기록에서 USDZ 파일 생성 | `RoomPlanModelExporter` |
| `ExportFormatting` | `House`와 `FloorPlanModel`을 `house.json`, SVG, DXF, OBJ, README 내용으로 변환. Application이 작성기 타깃을 import하지 않게 한다 | `HouseExportFormatter` |
| `PlanRasterizing` | `FloorPlanModel`을 PNG로 렌더링 | `CoreGraphicsPlanRasterizer` |
| `Archiving` | 폴더를 ZIP 파일로 묶기 | `ZipArchiver` |

데이터는 한 방향으로 흐른다.

1. `RoomPlanScanner`가 RoomPlan 결과를 받는다. 원본은 Codable 인코딩한 `Data`로 감싸고, 기하 정보는 Domain의 `ScannedScene`으로 옮긴다. (5.1)
2. `FileScanRepository`가 원본 `Data`와 문 보정을 저장한다. 읽을 때는 원본에서 `ScannedScene`을 다시 만든다. (5.2)
3. `HouseBuilder`가 `ScannedScene`과 문 보정으로 `House`를 만든다. 좌표축 변환, 벽과 문의 연결, 중복 제거를 여기서 한 번만 한다.
4. `FloorPlanProjector`가 `House`에서 `FloorPlanModel`을 만든다. 화면의 2D 평면도, SVG, DXF, PNG가 이것을 쓴다.
5. `HouseJSONWriter`가 `House`를 `house.json`으로 쓴다. (5.4, 5.5)

3단계부터 5단계까지는 Apple 프레임워크가 필요 없다. Mac에서 `swift test`로 합성 fixture를 써서 테스트한다.

### 5.1 스캔과 여러 방 병합

- `RoomCaptureView`를 SwiftUI에서 사용할 수 있도록 래핑한다.
- Application 계층의 `ScanSession` 하나가 방 순서, 처리 중 상태, 추적 상태를 관리한다. RoomPlan 호출은 `RoomScanning` 포트 뒤의 `RoomPlanScanner`가 한다.
- 다음 방으로 넘어갈 때 `stop(pauseARSession: false)`로 현재 방 스캔을 종료하고 기반 AR 세션을 유지한다. [S3]
- 방 후처리는 `RoomCaptureSessionDelegate`의 종료 데이터에서 `RoomBuilder`로 `CapturedRoom`을 만드는 한 경로로 통일한다. 기본 결과 프레젠테이션과 별도 후처리가 중복되지 않게 한다.
- 후처리가 완료된 방만 목록에 추가한다. 처리 중에는 다음 방·완료 버튼의 중복 입력을 막는다.
- 전체 완료를 누를 때 마지막 방이 스캔 중이면 먼저 종료하고 후처리를 기다린다. 완료된 방이 하나도 없으면 병합을 시작하지 않는다.
- 전체 완료 시 `StructureBuilder.capturedStructure(from:)`에 같은 좌표계의 방 배열을 전달한다. [S3][S9]
- 병합 실패 시 완료된 개별 방 데이터를 보존하고 실패를 표시한다.

**중단 정책:** 첫 버전의 정상 경로는 같은 실행 중 이어서 스캔하기다. 추적이 중단되면 새 방 추가를 멈춘다. 이전 좌표계 복구가 확인되면 이어가고, 복구할 수 없으면 완료된 방을 저장한 뒤 새 스캔을 시작하도록 안내한다. 앱을 완전히 종료한 뒤 다음 날 이어 스캔하는 기능은 후속 범위다. [S3]

### 5.2 저장 구조

각 스캔을 UUID로 식별하고 다음 데이터를 보관한다.

| 데이터 | 내용 |
| --- | --- |
| `manifest.json` | 앱 스키마 버전, 스캔 ID, 이름, 생성일·수정일, 완료·부분 결과 상태 |
| `record.json` | 문 보정. 앱 소유 형식 |
| `roomplan/<ID>.json` | 방별 `CapturedRoom`과 선택적인 병합 `CapturedStructure`의 Codable 출력. 저장소 밖에서는 불투명한 `RawCapture`로만 다룬다 |
| `model.usdz` | 현재 구조에서 생성한 3D 미리보기 파일 |

여기서 **원본 구조 데이터**는 RoomPlan이 반환한 구조화된 결과를 뜻한다. 카메라 영상이나 LiDAR 원시 프레임 전체를 저장하는 기능은 포함하지 않는다.

- 앱의 초기 `schemaVersion`은 `1`로 둔다. RoomPlan 자체 버전과 구분한다.
- 쓰기 작업은 임시 파일에 완료한 뒤 교체하고, 저장에 실패하면 기존 정상 파일을 유지한다.
- 기록 목록은 성공적으로 저장한 manifest를 기준으로 구성한다.
- 방 하나의 후처리가 끝날 때마다 부분 결과를 저장하고, 최종 병합 후 완료 기록으로 갱신한다. 이 체크포인트는 완료된 방의 보존을 위한 것이며, 종료된 AR 세션을 자동 복구한다는 뜻은 아니다.
- `model.usdz`는 다시 생성할 수 있는 파생 데이터다. 이 파일만 남기고 구조 데이터를 버리지 않는다.
- 문 보정만 바뀌면 `record.json`과 2D 표시를 갱신한다. 첫 버전에서 동일한 USDZ를 불필요하게 다시 생성하지 않는다.
- `roomplan/` 아래 파일이 구조의 유일한 원본이다. `ScannedScene`은 저장하지 않고 읽을 때마다 원본에서 다시 만든다.
- `record.json`과 `roomplan/` 아래 파일은 앱 내부 형식이다. 다른 프로그램에 읽으라고 주는 파일이 아니다.
- `house.json`과 내보내기 파일은 기기에 보관하지 않는다. 공유할 때 임시 폴더에 만들고 공유가 끝나면 지운다.

### 5.3 파일과 책임

아래는 앞으로 만들 파일의 제안 경로다. 아직 존재하는 앱 파일을 뜻하지 않는다. `Sources/` 아래 경로는 `Packages/HouseKit/Sources/`를 줄여 쓴 것이다.

| 경로 | 책임 |
| --- | --- |
| `Packages/HouseKit/Package.swift` | 타깃 네 개와 테스트 타깃, 타깃 사이의 의존 선언 |
| **Domain** | |
| `Sources/HouseDomain/ScannedScene.swift` | 스캔 결과의 면·객체·section을 담는 값 타입. RoomPlan 타입 없음 |
| `Sources/HouseDomain/ScanRecord.swift` | 기록, 요약, 완료·부분 상태, 불투명한 원본 `RawCapture` |
| `Sources/HouseDomain/DoorOverride.swift` | 문 보정 |
| `Sources/HouseDomain/House.swift` | 집의 구조 모델. 층, 벽, 개구부, 바닥, 공간, 객체 |
| `Sources/HouseDomain/HouseBuilder.swift` | 좌표축 변환, 벽·문 연결, 중복 제거, 보정 병합 |
| `Sources/HouseDomain/FloorPlanModel.swift` | 2D 벽 선분과 문·창문 기호 |
| `Sources/HouseDomain/FloorPlanProjector.swift` | `House`에서 벽 구간 분할과 기호 기하 계산 |
| **Application** | |
| `Sources/HouseApplication/Ports/` | 5.0의 포트 여섯 개 |
| `Sources/HouseApplication/ScanSession.swift` | 스캔 상태 기계. 권한, 방 순서, 처리 중, 추적 중단, 병합 |
| `Sources/HouseApplication/ScanLibrary.swift` | `SaveScan`, `ListScans`, `LoadScan`, `DeleteScan` |
| `Sources/HouseApplication/SetDoorSwing.swift` | 문 보정 설정과 해제 |
| `Sources/HouseApplication/MakeFloorPlan.swift` | 기록에서 `House`와 `FloorPlanModel` 생성 |
| `Sources/HouseApplication/ExportScan.swift` | 내보내기 종류별 파일 구성, 묶음의 전부 성공 규칙 |
| **Interface adapters** | |
| `Sources/HouseExportFormats/HouseJSONWriter.swift` | `House`를 `house.json`으로 인코딩. 필드 이름과 버전 소유 |
| `Sources/HouseExportFormats/SVGWriter.swift` | `FloorPlanModel`을 SVG 문자열로 변환 |
| `Sources/HouseExportFormats/DXFWriter.swift` | `FloorPlanModel`을 ASCII DXF로 변환 |
| `Sources/HouseExportFormats/ReadmeWriter.swift` | 묶음의 `README.md` 생성 |
| **Infrastructure** | |
| `Sources/HouseInfrastructure/RoomPlanScanner.swift` | `RoomCaptureSession`, `RoomBuilder`, `StructureBuilder` 호출. `RoomCaptureView` 제공 |
| `Sources/HouseInfrastructure/RoomPlanSceneMapper.swift` | `CapturedRoom`과 `CapturedStructure`를 `ScannedScene`으로 변환 |
| `Sources/HouseInfrastructure/AVCameraPermission.swift` | 카메라 권한 |
| `Sources/HouseInfrastructure/FileScanRepository.swift` | 5.2의 파일 저장 |
| `Sources/HouseInfrastructure/RoomPlanModelExporter.swift` | USDZ와 OBJ 생성 |
| `Sources/HouseInfrastructure/CoreGraphicsPlanRasterizer.swift` | 평면도 PNG 생성 |
| `Sources/HouseInfrastructure/ZipArchiver.swift` | ZIP 생성 |
| **Presentation과 조립 (앱 타깃)** | |
| `HouseScan.xcodeproj/project.pbxproj` | 앱 타깃, iOS 17 배포 기준, `HouseScan` 스킴, 로컬 패키지 연결 |
| `HouseScan/App/HouseScanApp.swift` | 앱 진입점 |
| `HouseScan/App/AppDependencies.swift` | 구현체를 만들어 유스케이스에 주입하는 유일한 곳 |
| `HouseScan/Info.plist` | 카메라 사용 이유 등 앱 설정 |
| `HouseScan/Capture/CaptureViewModel.swift`, `CaptureScreen.swift`, `RoomCaptureContainer.swift` | 스캔 화면. `ScanSession`을 호출 |
| `HouseScan/Library/ScanListViewModel.swift`, `ScanListView.swift` | 저장된 스캔 목록 |
| `HouseScan/Result/ResultViewModel.swift`, `ResultView.swift` | 2D 보기, 이름·저장·공유 |
| `HouseScan/Result/FloorPlanView.swift`, `DoorEditor.swift` | 평면도 렌더링, 문 선택, 경첩·열림 방향 보정 |
| `HouseScan/Result/ModelPreview.swift` | Quick Look USDZ 미리보기 |
| **테스트와 도구** | |
| `Packages/HouseKit/Tests/HouseDomainTests/` | `HouseBuilder`, `FloorPlanProjector`, 문 보정 |
| `Packages/HouseKit/Tests/HouseApplicationTests/` | 가짜 포트를 쓴 `ScanSession`, `ExportScan` 등 유스케이스 |
| `Packages/HouseKit/Tests/HouseExportFormatsTests/` | JSON, SVG, DXF, README 출력 |
| `Packages/HouseKit/Tests/HouseInfrastructureTests/` | `FileScanRepository`. 시뮬레이터에서 실행 |
| `docs/interchange/SPEC.md` | 교환 프로토콜 명세 |
| `docs/interchange/house.schema.json` | `house.json`의 JSON Schema |
| `docs/interchange/examples/` | 예시 `house.json`과 그에 대응하는 SVG |
| `tools/house2svg.py` | 명세만 보고 만든 참조 리더. 교환 문서 검증에 사용 |
| `scripts/check-architecture.sh` | 계층별 금지 import와 가져오기 코드 유무 검사 |
| `scripts/check-interchange.sh` | 예시와 테스트 출력을 JSON Schema와 참조 리더로 검사 |
| `docs/QA_RESULTS.md` | 8절 QA 케이스의 실행 기록 |
| **랜딩 페이지** | |
| `site/index.html`, `site/style.css` | 한 페이지 랜딩 페이지. 빌드 단계와 외부 의존이 없는 정적 파일 |
| `site/icon.svg`, `site/icon-180.png` | 페이지 아이콘과 파비콘 |
| `site/examples/read-house.mjs` | 페이지에 실린 `house.json` 읽기 예제의 원본 |
| `tools/make-icon.swift` | 아이콘 PNG를 그리는 스크립트. 앱 아이콘 1024px도 같은 스크립트로 만든다 |
| `scripts/check-site.sh` | 랜딩 페이지의 링크, 외부 요청, 예제 실행 검사 |

### 5.4 교환 프로토콜

임시 이름은 **house-interchange**다. 출시 이름이 정해지면 바꾼다. 명세는 `docs/interchange/SPEC.md`에 영어로 쓰고, JSON Schema와 예시 파일을 함께 둔다. 아래는 명세 초안이다. Task 1의 실기기 데이터를 본 뒤 Task 3에서 확정한다.

**문서 하나로 완결된다.** `house.json`만 있으면 평면도와 단순한 3D를 다시 만들 수 있다. 묶음의 다른 파일은 편의용 파생물이다.

**좌표 규칙.**

- 길이 단위는 미터, 각도 단위는 라디안이다.
- 오른손 좌표계이고 `+z`가 위다. 평면도는 `x`, `y` 평면이다. CAD, DXF, Blender의 관례와 같다.
- ARKit 세계 좌표는 미터 단위이고 `y`축이 중력과 평행하다. [S16] 빌더는 `(x, y, z)`를 `(x, -z, y)`로 옮긴다. RoomPlan 문서는 좌표계를 따로 명시하지 않으므로 이 변환은 Task 1에서 실기기로 확인한다.
- 원점은 스캔을 시작한 위치다. 의미 있는 기준점으로 쓰지 않는다.

**구조.**

```json
{
  "format": "house-interchange",
  "version": "1.0",
  "generator": { "name": "HouseScan", "version": "1.0.0", "source": "RoomPlan" },
  "id": "6F1C...",
  "name": "우리집",
  "createdAt": "2026-12-13T10:00:00Z",
  "units": "meter",
  "up": "+z",
  "levels": [
    {
      "id": "level-0",
      "index": 0,
      "walls": [
        { "id": "A1...", "start": [0.0, 0.0], "end": [4.2, 0.0],
          "length": 4.2, "baseElevation": 0.0, "height": 2.4, "confidence": "high" }
      ],
      "openings": [
        { "id": "B2...", "kind": "door", "wallId": "A1...",
          "offset": 1.6, "width": 0.9, "sillHeight": 0.0, "height": 2.1,
          "start": [1.15, 0.0], "end": [2.05, 0.0],
          "scannedOpen": true,
          "swing": { "hinge": "start", "side": "left", "source": "user" } }
      ],
      "floors": [ { "id": "C3...", "polygon": [[0, 0], [4.2, 0], [4.2, 3.1], [0, 3.1]] } ],
      "spaces": [ { "id": "D4...", "label": "bedroom", "center": [2.1, 1.5] } ],
      "objects": [
        { "id": "E5...", "category": "bed", "center": [3.0, 2.0, 0.3],
          "size": [1.5, 2.0, 0.6], "rotation": 1.5708 }
      ]
    }
  ]
}
```

**필드 규칙.**

- `walls`. 벽은 평면도 위의 선분과 높이다. 두께 필드는 없다. RoomPlan이 벽체 두께를 측정하지 않기 때문이다. 곡선 벽은 여러 선분으로 나누고 같은 `sourceId`를 준다. 높이가 일정하지 않은 벽은 선택 필드 `profile`에 벽 평면 위의 다각형을 넣는다. [S14]
- `openings`. `kind`는 `door`, `window`, `opening` 중 하나다. `wallId`가 있으면 `offset`은 벽의 `start`에서 개구부 중심까지의 거리다. 부모 벽을 찾지 못하면 `wallId`와 `offset`은 `null`이고 `start`, `end`만 쓴다. 읽는 프로그램은 `wallId`가 `null`인 개구부로 벽을 자르지 않는다.
- `swing`. `hinge`는 개구부의 `start`와 `end` 중 경첩이 있는 쪽이다. `side`는 `start`에서 `end`를 바라볼 때 문이 열리는 쪽이며 `left` 또는 `right`다. 화면 방향과 무관하다. 방향을 모르면 `swing`은 `null`이다. `scannedOpen`은 스캔 당시의 열림 상태이며 `swing`을 추론하는 근거로 쓰지 않는다.
- `spaces`. RoomPlan의 section이다. `label`은 `livingRoom`, `kitchen`, `diningRoom`, `bedroom`, `bathroom`, `unidentified` 중 하나다. [S15] 방의 경계 다각형은 v1에 없다.
- `objects`. RoomPlan이 인식한 가구와 설비의 경계 상자다. 꾸미기용 가구 배치가 아니다.
- `id`. RoomPlan이 준 UUID를 그대로 쓴다. 같은 스캔을 다시 내보내도 같은 `id`가 나온다.

**벽 길이.**

`walls`의 모든 벽은 `length`를 필수 필드로 갖는다. 값은 `start`에서 `end`까지의 평면 거리이며 단위는 미터다. 다른 숫자와 같은 네 자리 반올림 규칙을 따른다. 다른 프로그램이 거리를 계산하지 않고도 벽의 크기를 읽고 도면에 숫자를 찍을 수 있게 하려고 넣는다. `start`와 `end`가 기준이며, `length`가 그 거리와 0.0001 m 넘게 어긋나면 읽는 프로그램은 두 점 사이 거리를 쓴다.

**버전과 확장.**

- `version`은 `주.부` 형식이다. 필드 추가는 부 버전을 올린다. 필드 삭제나 의미 변경은 주 버전을 올린다.
- 읽는 프로그램은 모르는 필드를 무시한다. 주 버전이 다르면 읽기를 거부한다.
- 다른 프로그램이 자기 데이터를 넣을 때는 각 객체의 `extensions` 아래에 자기 이름을 키로 쓴다.

**명세 검증.** 명세만 보고 만든 참조 리더 `tools/house2svg.py`가 `house.json`을 SVG로 그린다. 앱이 만든 SVG와 벽 선분, 개구부 위치가 일치해야 한다. 앱 밖의 두 번째 구현이 있어야 명세에 빠진 내용이 드러난다.

### 5.5 내보내기 형식

| 파일 | 용도 | 만드는 방법 |
| --- | --- | --- |
| `house.json` | 다른 프로그램과 AI가 읽는 구조 데이터 | `House`를 JSON으로 인코딩. 키 순서를 고정 |
| `plan.svg` | 브라우저, 벡터 편집기, AI | `FloorPlanModel`에서 생성. `viewBox` 단위는 미터 |
| `plan.dxf` | CAD 프로그램 | ASCII DXF R12. `LINE`, `ARC`, `TEXT`를 사용. 레이어는 `WALL`, `DOOR`, `WINDOW`, `OPENING`, `DIM`. `DIM`은 벽 길이를 밀리미터 정수로 적은 `TEXT`다. 좌표 단위는 밀리미터. 건축·인테리어 CAD 도면의 관례를 따른 판단이다 |
| `plan.png` | 이미지를 받는 AI, 빠른 확인 | 평면도 뷰를 고정 해상도로 렌더링. 축척 막대 포함 |
| `model.usdz` | Apple 기기, Blender | `CapturedStructure.export`. 저장된 파일을 복사 [S9][S12] |
| `model.obj` | 대부분의 3D 프로그램 | 아래 prototype으로 방법을 정함 |
| `README.md` | AI와 사람 | 파일 구성, 좌표 규칙, 방·벽·문 개수, 층별 벽 길이 표, 명세 링크 |
| `source/roomplan.json` | 디버깅, RoomPlan을 직접 쓰는 개발자 | `CapturedStructure`의 Codable 출력. 명세 밖이며 형식 유지를 약속하지 않음 |

**OBJ 생성 방법은 prototype으로 정한다.** 두 후보를 Task 7 시작 시 비교한다.

- 후보 A. ModelIO로 `model.usdz`를 읽어 OBJ로 쓴다. 코드는 몇 줄이다. ModelIO가 OBJ 쓰기를 지원한다는 사실은 문서로 확인했다. [S13] RoomPlan USDZ를 읽었을 때 형상과 축척이 유지되는지는 확인하지 않았다.
- 후보 B. `House`에서 직접 만든다. 벽을 개구부 구간으로 나눈 사각 면으로 쓴다. 시뮬레이터에서 테스트할 수 있고 좌표축이 교환 문서와 같다.

후보 A의 결과가 Blender에서 올바른 축척과 위 방향으로 열리면 A를 쓴다. 아니면 B를 쓴다.

**결정(2026-12-13).** 후보 B를 쓴다. 시험할 실제 스캔 USDZ가 없었고, 후보 B는 Mac에서 테스트로 검증할 수 있다. `OBJWriter`는 OBJ 관례에 맞춰 `y`를 위로 쓴다. 교환 문서의 `(x, y, z)`가 OBJ의 `(x, z, -y)`가 된다.

**AI에게 넘기는 경로.** `house.json`은 글만 읽는 AI에게, `plan.png`는 이미지를 받는 AI에게 준다. `README.md`는 두 파일을 해석하는 규칙을 담는다. 결과 화면의 공유 메뉴에서 `house.json`과 `README.md`만 따로 고를 수 있다.

### 5.6 묶음과 전달

- 공유 메뉴의 항목은 `전체 묶음`, `3D 모델`, `평면도`, `구조 데이터`다.
- `전체 묶음`은 5.5의 파일을 폴더 하나에 담아 ZIP으로 만든다. 파일 이름은 `<스캔 이름>.zip`이다. 전용 확장자를 만들지 않는다. 어느 데스크탑에서도 추가 프로그램 없이 풀린다.
- 전달은 iOS 공유 시트에 맡긴다. AirDrop, 파일 앱, iCloud Drive, 메일이 포함된다. 앱은 서버나 계정을 두지 않는다.
- ZIP은 `NSFileCoordinator`의 `forUploading` 옵션으로 만든다. Foundation에는 공개된 ZIP 쓰기 API가 없다. macOS에서 `testZipRoundTrip`이 결과를 `/usr/bin/unzip`으로 풀어 확인했다. iOS 실기기에서의 동작은 QA-EXP-07이 확인한다.
- 묶음은 임시 폴더에서 전부 만든 뒤 공유한다. 한 형식이라도 실패하면 묶음을 공유하지 않고 실패한 형식을 알린다. 개별 형식 공유는 그 형식만 성공하면 된다.

## 6. 구현 작업

작업은 순서대로 진행한다. Task 9는 앱 작업과 독립이다. 각 작업의 완료 기준은 8절의 QA 케이스다. 작업에 적힌 QA 케이스가 모두 통과해야 그 작업이 끝난다. 각 작업이 끝나면 `docs/QA_RESULTS.md`에 결과를 적고 변경을 별도 커밋으로 남긴다.

테스트는 구현보다 먼저 쓴다. 자동 QA 케이스는 테스트 이름과 일대일로 대응한다.

### Task 1: 골격과 단일 방 스캔

**Files:** `Package.swift`와 타깃 네 개, 앱 타깃, `AppDependencies`, Info.plist, `ScanSession`, 포트 `RoomScanning`·`CameraPermission`, `RoomPlanScanner`, `RoomPlanSceneMapper`, `AVCameraPermission`, `ScannedScene`, `ScanRecord`, 스캔 화면, `scripts/check-architecture.sh` 생성.

**Interfaces:**

- `RoomScanning`: `isSupported: Bool`, `start() async throws`, `finishRoom() async throws -> RoomCapture`, `merge(_ rooms: [RoomCapture]) async throws -> StructureCapture`, `events: AsyncStream<ScannerEvent>`, `cancel()`.
- `RoomCapture`: 방 ID, `ScannedScene`, 불투명한 원본 `RawCapture`. `StructureCapture`도 같은 구성이다.
- `ScannerEvent`: `trackingInterrupted`, `trackingRecovered`.
- `@MainActor ScanSession`: `start() async`, `finishRoom() async`, `finishStructure() async`, `cancel()`, `state: ScanState`.
- `ScanState`: `unsupported`, `permissionDenied`, `ready`, `scanning`, `processingRoom`, `betweenRooms`, `trackingInterrupted`, `merging`, `complete`, `failed`.

- [ ] 패키지와 타깃 의존을 만든다. `scripts/check-architecture.sh`를 쓰고 빈 골격에서 통과시킨다.
- [ ] 가짜 `RoomScanning`과 가짜 `CameraPermission`을 테스트 타깃에 만든다.
- [ ] `testUnsupportedDeviceNeverStartsScanner`, `testDeniedPermissionNeverStartsScanner`, `testRepeatedFinishAddsRoomOnce`를 쓴다.
- [ ] `ScanSession`의 단일 방 경로를 구현한다.
- [ ] `RoomPlanScanner`와 `RoomPlanSceneMapper`를 구현한다. 방 후처리는 5.1의 한 경로만 쓴다.
- [ ] iOS 17 앱 타깃과 스캔 화면을 만들고 카메라 사용 이유를 설정한다.
- [ ] 치수를 아는 벽과 문을 스캔해 원본 JSON을 꺼낸다. `Surface.dimensions`의 축 순서, 세계 좌표의 위 방향, `polygonCorners`의 좌표 기준을 확인하고 `docs/DEVICE_CHECKS.md`에 적는다.

**완료 기준:** QA-ARCH-01, QA-ARCH-02, QA-SCAN-01부터 QA-SCAN-05까지 통과.

### Task 2: 여러 방 수집과 병합

**Files:** `ScanSession`, `RoomPlanScanner`, 스캔 화면 수정.

- [ ] `testTrackingLossBlocksUnalignedRoom`, `testFinishWaitsForLastRoom`, `testEmptyScanDoesNotMerge`, `testMergeFailureKeepsRooms`를 쓴다.
- [ ] 같은 세션을 유지하는 `다음 방` 흐름과 중복 동작 방지를 구현한다.
- [ ] `StructureBuilder`를 이용한 최종 병합과 실패 시 개별 방 보존을 구현한다.
- [ ] 추적 중단 시 복구 또는 완료된 방 저장 경로를 화면에 연결한다.

**완료 기준:** QA-MERGE-01부터 QA-MERGE-05까지 통과.

### Task 3: 집 모델과 교환 문서 명세

**Files:** `House`, `HouseBuilder`, `HouseJSONWriter` 생성. `docs/interchange/SPEC.md`, `house.schema.json`, `examples/`, `scripts/check-interchange.sh` 생성.

**Interfaces:**

- `ScannedScene`: 면, 객체, section의 배열. 면은 ID, 종류, 변환 행렬, 크기, 부모 ID, 다각형 꼭짓점, 곡선, 층, 신뢰도를 가진다.
- `HouseBuilder.build(scene: ScannedScene, overrides: [DoorOverride], info: ScanSummary) -> House`: 순수 함수.
- `HouseJSONWriter.write(_ house: House) -> Data`: 순수 함수. 5.4의 구조를 출력한다. 읽기 함수는 만들지 않는다.

- [ ] 폭 0.90m의 문과 회전된 벽을 가진 합성 `ScannedScene` fixture를 만든다. 실제 측정 데이터와 구분한다. 축 순서는 Task 1에서 확인한 값을 따른다.
- [ ] `testAxisConversionKeepsLengthsAndUp`, `testOpeningOffsetMatchesWallPosition`, `testParentlessDoorHasNullWallId`, `testMergedSurfacesAppearOnce`, `testSwingIsNullWithoutOverride`, `testEncodingIsDeterministic`을 쓴다.
- [ ] `HouseBuilder`와 `HouseJSONWriter`를 구현한다.
- [ ] `SPEC.md`와 `house.schema.json`을 쓴다. Schema는 명세에 없는 필드를 `extensions` 밖에서 허용하지 않는다.
- [ ] fixture에서 만든 `house.json`을 `examples/`에 둔다. `check-interchange.sh`가 모든 예시를 Schema로 검사하게 한다.

**완료 기준:** QA-IX-01부터 QA-IX-07까지 통과.

### Task 4: 기본 평면도와 문·창문 표시

**Files:** `FloorPlanModel`, `FloorPlanProjector`, `MakeFloorPlan`, `FloorPlanView`, `ResultViewModel`, `ResultView` 생성.

**Interfaces:**

- `FloorPlanModel`: 개구부 구간을 제외한 벽 선분, 문·창문·개구부 기호, 표시 경계, 원본 ID를 보유한다.
- `FloorPlanProjector.project(_ house: House) -> FloorPlanModel`: 순수 함수. 문의 `swing`이 있으면 문짝과 원호를 만든다.

- [ ] `testDoorGapMatchesWidth`, `testRotatedWallGapStaysOnWall`, `testParentlessDoorDoesNotCutUnrelatedWall`, `testMergedSurfacesAreNotRepeatedPerRoom`을 쓴다.
- [ ] 벽 구간 제외, 창문 기호, 축척과 확대·이동을 구현한다.

**완료 기준:** QA-PLAN-01부터 QA-PLAN-06까지 통과.

### Task 5: 선택적인 문 방향 보정

**Files:** `DoorOverride`, `SetDoorSwing`, `DoorEditor` 생성. `HouseBuilder`, `FloorPlanView` 수정.

**Interfaces:**

- `DoorOverride`: 원본 문 ID, 개구부의 `start`·`end` 기준 경첩 선택, `start`에서 `end`를 볼 때의 열림 쪽.
- `SetDoorSwing.execute(scanID:doorID:swing:)`: `swing`이 `nil`이면 보정을 해제한다.

- [ ] `testOpenStateAloneCreatesNoSwingArc`, `testOverrideSurvivesViewportRotation`, `testOverrideLeavesRawCaptureUntouched`를 쓴다.
- [ ] 문을 탭해 경첩과 열림 방향을 선택하거나 해제하는 편집 화면을 구현한다.

**완료 기준:** QA-DOOR-01부터 QA-DOOR-04까지 통과.

### Task 6: 저장·다시 열기·3D 미리보기

**Files:** 포트 `ScanRepository`·`ModelExporting`, `ScanLibrary`, `FileScanRepository`, `RoomPlanModelExporter`, 목록 화면, `ModelPreview` 생성.

**Interfaces:**

- `ScanRepository`: `list() async throws -> [ScanSummary]`, `save(_ record: ScanRecord) async throws`, `load(id: UUID) async throws -> ScanRecord`, `delete(id: UUID) async throws`.
- `ScanSummary`: ID, 이름, 생성일·수정일, 방 수, 부분 결과 여부.
- `ModelExporting`: `usdz(for record: ScanRecord) async throws -> URL`, `obj(for record: ScanRecord) async throws -> URL`.

- [ ] `testRoundTripPreservesGeometryAndOverrides`, `testFailedWritePreservesPreviousRecord`, `testCorruptRecordDoesNotHideOtherScans`, `testEachFinishedRoomIsCheckpointed`를 쓴다.
- [ ] 저장, 목록, 다시 열기, 삭제를 구현한다.
- [ ] 완료된 방별 부분 저장과 최종 완료 기록 갱신을 `ScanSession`에 연결한다.
- [ ] USDZ 생성과 Quick Look 미리보기를 연결한다. [S7][S9]

**완료 기준:** QA-STORE-01부터 QA-STORE-05까지, QA-3D-01 통과.

### Task 7: 내보내기와 묶음 공유

**Files:** 포트 `PlanRasterizing`·`Archiving`, `ExportScan`, `SVGWriter`, `DXFWriter`, `ReadmeWriter`, `CoreGraphicsPlanRasterizer`, `ZipArchiver` 생성. `RoomPlanModelExporter`, `ResultView` 수정. `tools/house2svg.py` 생성. `scripts/check-interchange.sh` 수정.

**Interfaces:**

- `SVGWriter.write(_ plan: FloorPlanModel) -> String`, `DXFWriter.write(_ plan: FloorPlanModel) -> String`: 순수 함수.
- `ReadmeWriter.write(_ house: House, files: [ExportFile]) -> String`: 순수 함수.
- `ExportKind`: `bundle`, `model3D`, `plan2D`, `data`.
- `ExportScan.execute(_ kind: ExportKind, scanID: UUID) async throws -> URL`: 임시 폴더에 파일을 만들고 공유할 URL을 돌려준다.

- [ ] prototype 1. `NSFileCoordinator`로 폴더를 ZIP으로 만들고 macOS에서 풀리는지 확인한다. 실패하면 ZIPFoundation을 추가한다.
- [ ] prototype 2. 5.5의 OBJ 후보 A를 실제 스캔 USDZ로 시험하고 Blender에서 축척과 위 방향을 확인한다. 결과에 따라 후보를 정하고 이 문서에 적는다.
- [ ] `testSVGWallLengthsMatchHouse`, `testDXFWallLengthsMatchHouseInMillimeters`, `testDXFUsesOnlyDeclaredLayers`, `testUnknownSwingDrawsNoArc`, `testBundleFailsWholeWhenOneFormatFails`, `testReadmeCountsMatchHouse`를 쓴다.
- [ ] 작성기, PNG 렌더링, ZIP 묶음, `ExportScan`을 구현한다.
- [ ] `tools/house2svg.py`를 `SPEC.md`만 보고 구현한다. `check-interchange.sh`가 참조 리더의 벽 선분과 개구부 위치를 앱의 SVG와 비교하게 한다. 구현 중 명세에 빠진 내용을 발견하면 명세를 고친다.
- [ ] 결과 화면에 공유 메뉴 네 항목을 연결한다. 3D 파일에는 2D 문 보정이 반영되지 않는다는 점을 메뉴에서 혼동하지 않게 한다.

**완료 기준:** QA-IX-08, QA-EXP-01부터 QA-EXP-12까지, QA-AI-01, QA-AI-02 통과.

### Task 8: 실제 집에서 전체 흐름 검증

**Files:** 필요한 기존 파일 수정. `docs/QA_RESULTS.md`와 `docs/DEVICE_CHECKS.md` 갱신.

- [ ] 8절의 모든 QA 케이스를 출시 후보 빌드 하나에서 다시 실행한다.
- [ ] 가림·거울·유리 등에서 누락 또는 오분류가 생길 때 재스캔 안내가 적절한지 확인한다. Apple도 거울·유리 등 어려운 스캔 조건을 설명한다. [S11]
- [ ] 문 폭과 벽 길이 일부를 실측과 비교해 관측 오차를 `docs/DEVICE_CHECKS.md`에 적는다. 이를 전체 환경의 보장 정확도로 일반화하지 않는다.

**완료 기준:** QA-SCOPE-01, QA-FREE-01, QA-FAIL-01, QA-E2E-01 통과. 8절의 모든 케이스가 같은 빌드에서 통과.

### Task 9: 랜딩 페이지

**Files:** `site/index.html`, `site/style.css`, `site/icon.svg`, `site/icon-180.png`, `site/examples/read-house.mjs`, `tools/make-icon.swift`, `scripts/check-site.sh` 생성. 앱 타깃의 `AppIcon` 추가.

페이지는 정적 파일 하나다. 프레임워크, 빌드 단계, 외부 글꼴, CDN, 분석 스크립트를 쓰지 않는다. 글꼴은 시스템 글꼴을 쓴다. 넓은 여백, 큰 제목, 절제한 색, 밝은 모드와 어두운 모드를 갖춘다. 언어는 한국어이고 명세 링크는 영어 문서로 간다.

구성은 위에서 아래로 다섯 부분이다.

1. **첫 화면.** 아이콘, 이름, 한 줄 설명, GitHub 버튼.
2. **사용 방법.** 스캔, 확인, 내보내기의 세 단계.
3. **다운로드.** 앱을 받는 방법. App Store에 출시하기 전에는 출시 예정이라는 문구와 GitHub에서 소스를 받아 빌드하는 방법만 싣는다. 존재하지 않는 App Store 링크를 만들지 않는다.
4. **다른 서비스에서 받기.** 서비스 개발자를 위한 안내다. 사용자가 공유 시트로 보낸 ZIP 또는 `house.json`을 받는 두 경로를 설명한다. 웹 서비스는 파일 업로드로 받는다. iOS 앱은 공유 확장이나 문서 형식 선언으로 공유 시트에 나타난다. 이어서 `house.json`을 읽는 짧은 예제 코드, 명세, JSON Schema, 예시 파일의 링크를 싣는다.
5. **바닥글.** GitHub 링크와 라이선스.

- [ ] `scripts/check-site.sh`를 먼저 쓴다.
- [ ] `tools/make-icon.swift`로 아이콘을 만든다. 평면도를 단순화한 도형 하나를 쓴다.
- [ ] 페이지를 구현한다. 예제 코드는 `site/examples/read-house.mjs`의 내용과 같아야 한다.
- [ ] 같은 아이콘으로 앱 타깃의 `AppIcon`을 채운다.

**완료 기준:** QA-SITE-01부터 QA-SITE-05까지 통과.

## 7. 검증 실행 방식

실행 환경은 macOS의 Xcode와 LiDAR 지원 실기기다. Domain, Application, Interface adapters의 테스트는 Mac에서 시뮬레이터 없이 실행한다. Infrastructure의 저장 테스트는 시뮬레이터에서 실행한다. 실제 스캔 검증은 실기기에서 수행한다. [S10]

순수 계층 테스트:

```bash
swift test --package-path Packages/HouseKit --filter 'HouseDomainTests|HouseApplicationTests|HouseExportFormatsTests'
```

계층 규칙과 교환 문서 검사:

```bash
scripts/check-architecture.sh
```

```bash
scripts/check-interchange.sh
```

앱 빌드 확인:

```bash
xcodebuild -project HouseScan.xcodeproj -scheme HouseScan -destination 'generic/platform=iOS Simulator' build
```

시뮬레이터 테스트 대상은 먼저 다음 명령으로 실제 환경에서 선택한다.

```bash
xcodebuild -project HouseScan.xcodeproj -scheme HouseScan -showdestinations
```

선택한 시뮬레이터의 실제 UDID를 사용한다. 아래 토큰은 실행 시 교체한다.

```bash
xcodebuild -project HouseScan.xcodeproj -scheme HouseScan -destination 'id=<SIMULATOR_UDID>' test
```

이 문서를 작성하면서 위 명령을 실행한 것은 아니다. 패키지 테스트가 Mac에서 돌아가려면 순수 계층 타깃이 macOS를 지원 플랫폼으로 선언해야 한다.

## 8. QA 테스트 케이스와 완료 기준

### 8.1 완료 규칙

- 아래 모든 QA 케이스가 같은 빌드에서 통과하면 작업이 완료된 것으로 본다. 통과하지 못한 케이스가 하나라도 있으면 완료가 아니다.
- 실행 결과는 `docs/QA_RESULTS.md`에 케이스 ID, 통과 여부, 날짜, 빌드 커밋, 기기와 OS 버전, 증거를 적는다. 증거는 명령 출력, 스크린샷, 측정값 중 하나다.
- 케이스의 기대 결과를 통과시키려고 고치지 않는다. 케이스를 바꾸거나 빼려면 사용자의 승인이 필요하고, 바꾼 이유를 이 절에 남긴다.
- 스캔 정확도 자체는 합격 기준이 아니다. 실측과의 차이는 기록만 한다. 합격 기준은 앱이 RoomPlan의 값을 손실이나 왜곡 없이 전달하는지다.

종류. **자동**은 테스트나 스크립트가 판정한다. **시뮬**은 시뮬레이터에서 사람이 확인한다. **실기기**는 LiDAR iPhone에서 사람이 확인한다. **Mac**은 전달받은 파일을 Mac에서 사람이 확인한다.

### 8.2 요구사항

| ID | 요구사항 | 출처 |
| --- | --- | --- |
| R1 | 핵심 기능을 무료로, 계정 없이 쓴다 | 1.1 |
| R2 | 지원하지 않는 기기와 권한 거부를 안내한다 | 2.1 |
| R3 | 방 하나를 스캔해 구조를 얻는다 | 1.1 |
| R4 | 같은 층의 여러 방을 하나의 구조로 합친다 | 1.2 |
| R5 | 벽·문·창문·개구부가 있는 2D 평면도를 보여 준다 | 1.1 |
| R6 | 문 방향을 선택적으로 보정한다 | 1.2 |
| R7 | 기기에 저장하고 다시 열고 삭제한다 | 1.2 |
| R8 | 3D로 확인한다 | 1.2 |
| R9 | 다른 프로그램이 쓸 수 있는 교환 프로토콜을 문서로 제공한다 | 1.1 |
| R10 | 보통의 3D 파일과 도면 파일로 내보낸다 | 1.1 |
| R11 | 데스크탑으로 쉽게 옮긴다 | 1.1 |
| R12 | AI에게 넘길 수 있다 | 1.1 |
| R13 | 스캐너 전용이다. 밖에서 앱으로 가져오지 않는다 | 1.1 |
| R14 | Clean Architecture의 의존 규칙을 지킨다 | 5.0 |
| R15 | 실패를 성공으로 표시하지 않고 기존 데이터를 지킨다 | Review Focus |
| R16 | 사용 방법, 다운로드 방법, 다른 서비스의 연동 방법을 담은 한 페이지 랜딩 페이지가 있다. GitHub 링크와 아이콘이 있다 | 1.1 |

### 8.3 케이스

**구조 (R14)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-ARCH-01 | 자동 | `scripts/check-architecture.sh` 실행 | `HouseDomain`은 Foundation과 simd만 import한다. `HouseApplication`과 `HouseExportFormats`는 거기에 `HouseDomain`만 더한다. RoomPlan, ARKit, ModelIO import는 `HouseInfrastructure`에만 있다. SwiftUI import는 앱 타깃에만 있다 |
| QA-ARCH-02 | 자동 | 7절의 `swift test` 명령을 Mac에서 실행 | 시뮬레이터 없이 순수 계층 테스트가 모두 통과한다 |

**스캔 (R2, R3)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-SCAN-01 | 자동 | `testUnsupportedDeviceNeverStartsScanner` | 상태가 `unsupported`이고 스캐너의 `start`가 불리지 않는다 |
| QA-SCAN-02 | 자동 | `testDeniedPermissionNeverStartsScanner` | 상태가 `permissionDenied`이고 스캐너의 `start`가 불리지 않는다 |
| QA-SCAN-03 | 자동 | `testRepeatedFinishAddsRoomOnce` | 완료 이벤트가 두 번 와도 방이 한 번만 기록된다 |
| QA-SCAN-04 | 시뮬 | 시뮬레이터에서 `새 스캔`을 누른다 | 빈 카메라 화면 대신 지원하지 않는 기기라는 안내가 나온다 |
| QA-SCAN-05 | 실기기 | 카메라 권한을 거부한 뒤 `새 스캔`을 누른다. 권한을 허용하고 방 하나를 스캔해 `전체 완료`를 누른다 | 거부 상태에서는 설정으로 가는 안내가 나온다. 허용 뒤에는 결과 화면에 벽과 문이 하나 이상 나온다 |

**여러 방 (R4, R15)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-MERGE-01 | 자동 | `testTrackingLossBlocksUnalignedRoom` | 추적 손실 뒤 복구되지 않은 방이 방 배열에 들어가지 않는다 |
| QA-MERGE-02 | 자동 | `testFinishWaitsForLastRoom` | 마지막 방의 후처리가 끝난 뒤에만 병합이 시작된다 |
| QA-MERGE-03 | 자동 | `testEmptyScanDoesNotMerge` | 완료된 방이 없으면 병합을 부르지 않는다 |
| QA-MERGE-04 | 자동 | `testMergeFailureKeepsRooms` | 병합이 실패하면 상태가 `failed`이고 완료된 방은 부분 결과로 남는다 |
| QA-MERGE-05 | 실기기 | 문으로 이어진 방 두 개와 복도 또는 거실을 `다음 방`으로 이어 스캔한다 | 평면도에서 방들의 상대 위치가 실제와 같다. 두 방 사이의 문이 한 번만 나온다 |

**평면도 (R5)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-PLAN-01 | 자동 | `testDoorGapMatchesWidth` | 제외된 벽 구간이 fixture의 0.90m와 같다 |
| QA-PLAN-02 | 자동 | `testRotatedWallGapStaysOnWall` | 90도 회전한 벽에서도 제외 구간이 벽 위에 있고 폭이 같다 |
| QA-PLAN-03 | 자동 | `testParentlessDoorDoesNotCutUnrelatedWall` | 부모 벽이 없는 문이 어떤 벽도 자르지 않는다 |
| QA-PLAN-04 | 자동 | `testMergedSurfacesAreNotRepeatedPerRoom` | 병합된 문 하나가 기호 하나로 나온다 |
| QA-PLAN-05 | 실기기 | QA-MERGE-05의 결과에서 닫힌 문, 열린 문, 문 없는 통로, 창문을 본다 | 문 구간이 막힌 벽으로 보이지 않는다. 통로와 창문이 문과 다른 기호로 나온다 |
| QA-PLAN-06 | 실기기 | 평면도를 확대, 이동, 회전한다 | 벽 사이의 비율이 변하지 않는다 |

**문 보정 (R6)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-DOOR-01 | 자동 | `testOpenStateAloneCreatesNoSwingArc` | 스캔 때 열려 있던 문도 보정이 없으면 원호가 없다 |
| QA-DOOR-02 | 자동 | `testOverrideSurvivesViewportRotation` | 화면을 회전해도 문이 같은 공간 방향으로 열린다 |
| QA-DOOR-03 | 자동 | `testOverrideLeavesRawCaptureUntouched` | 보정 전후의 원본 `RawCapture` 바이트가 같다 |
| QA-DOOR-04 | 실기기 | 문 하나에 경첩과 방향을 지정하고 저장한다. 앱을 종료하고 다시 연다. 보정을 해제한다 | 다시 열어도 같은 원호가 나온다. 해제하면 원호가 사라진다. 보정하지 않은 문에는 원호가 없다 |

**저장 (R7, R15)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-STORE-01 | 자동 | `testRoundTripPreservesGeometryAndOverrides` | 저장하고 읽은 기록의 방 ID, 구조, 보정, 버전이 같다 |
| QA-STORE-02 | 자동 | `testFailedWritePreservesPreviousRecord` | 쓰기 실패를 주입해도 이전 기록을 읽을 수 있다 |
| QA-STORE-03 | 자동 | `testCorruptRecordDoesNotHideOtherScans` | 손상된 기록이 하나 있어도 나머지가 목록에 나온다 |
| QA-STORE-04 | 자동 | `testEachFinishedRoomIsCheckpointed` | 방 하나의 후처리가 끝날 때마다 부분 결과가 저장된다 |
| QA-STORE-05 | 실기기 | 스캔 두 개를 저장한다. 앱을 종료하고 다시 연다. 하나를 열고 다른 하나를 삭제한다 | 목록에 이름과 생성일이 나온다. 연 기록의 평면도가 저장 전과 같다. 삭제한 기록은 다시 실행해도 없다 |

**3D (R8)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-3D-01 | 실기기 | 저장한 기록에서 3D 미리보기를 연다 | Quick Look에서 모델이 열리고 회전과 확대가 된다 |

**교환 프로토콜 (R9)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-IX-01 | 자동 | `scripts/check-interchange.sh` | `examples/`의 모든 `house.json`이 `house.schema.json` 검사를 통과한다 |
| QA-IX-02 | 자동 | `testEncodingIsDeterministic` | 같은 입력이 같은 바이트의 JSON을 낸다 |
| QA-IX-03 | 자동 | `testAxisConversionKeepsLengthsAndUp` | 변환 뒤 벽 길이가 같고 벽 높이가 `+z` 방향이다 |
| QA-IX-04 | 자동 | `testOpeningOffsetMatchesWallPosition` | `offset`과 `width`로 계산한 구간이 `start`, `end`와 같다 |
| QA-IX-05 | 자동 | `testParentlessDoorHasNullWallId` | 부모 벽이 없는 문의 `wallId`가 `null`이다 |
| QA-IX-06 | 자동 | `testSwingIsNullWithoutOverride`, `testMergedSurfacesAppearOnce` | 보정 없는 문의 `swing`이 `null`이다. 병합된 문이 한 번만 나온다 |
| QA-IX-07 | 검토 | 앱 코드를 보지 않은 사람이나 AI에게 `SPEC.md`만 주고 `house.json` 예시의 평면도를 설명하게 한다 | 좌표 규칙, 벽, 개구부, `swing`을 명세만으로 설명한다. 답하지 못한 항목은 명세에 보완한다 |
| QA-IX-08 | 자동 | `scripts/check-interchange.sh`의 참조 리더 비교 | `tools/house2svg.py`가 그린 벽 선분과 개구부 위치가 앱의 SVG와 1mm 안에서 일치한다 |

**내보내기와 전달 (R10, R11, R15)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-EXP-01 | 자동 | `testSVGWallLengthsMatchHouse` | SVG에서 다시 읽은 벽 길이가 `House`와 같다 |
| QA-EXP-02 | 자동 | `testDXFWallLengthsMatchHouseInMillimeters` | DXF의 벽 길이가 `House`의 길이에 1000을 곱한 값과 같다 |
| QA-EXP-03 | 자동 | `testDXFUsesOnlyDeclaredLayers` | DXF의 모든 개체가 `WALL`, `DOOR`, `WINDOW`, `OPENING` 중 하나에 속한다 |
| QA-EXP-04 | 자동 | `testUnknownSwingDrawsNoArc` | `swing`이 `null`인 문은 SVG와 DXF 모두에 원호가 없다 |
| QA-EXP-05 | 자동 | `testBundleFailsWholeWhenOneFormatFails` | 한 형식의 실패를 주입하면 묶음 URL이 나오지 않고 실패한 형식이 오류에 담긴다 |
| QA-EXP-06 | 자동 | `testReadmeCountsMatchHouse` | README의 벽, 문, 창문, 공간 개수가 `House`와 같다 |
| QA-EXP-07 | Mac | 결과 화면에서 `전체 묶음`을 AirDrop으로 Mac에 보낸다. Finder에서 더블클릭한다 | 추가 프로그램 없이 풀린다. `house.json`, `plan.svg`, `plan.dxf`, `plan.png`, `model.usdz`, `model.obj`, `README.md`, `source/roomplan.json`이 있다 |
| QA-EXP-08 | Mac | `model.usdz`를 Quick Look으로 연다 | 집 구조가 보인다 |
| QA-EXP-09 | Mac | `model.obj`를 Blender로 가져온다. 벽 하나의 길이를 잰다 | 바닥이 아래, 벽이 위로 선다. 잰 길이가 `house.json`의 같은 벽과 1cm 안에서 일치한다 |
| QA-EXP-10 | Mac | `plan.svg`를 브라우저로, `plan.png`를 미리보기로 연다 | 앱의 평면도와 같은 모양이다. PNG에 축척 막대가 있다 |
| QA-EXP-11 | Mac | `plan.dxf`를 CAD 프로그램 하나로 연다. 벽 하나의 길이를 잰다 | 오류 없이 열린다. 레이어 네 개가 보인다. 잰 길이가 밀리미터 단위로 `house.json`의 같은 벽과 일치한다 |
| QA-EXP-12 | 실기기 | 공유 메뉴의 `3D 모델`, `평면도`, `구조 데이터`를 각각 파일 앱에 저장한다 | 각 항목이 자기 형식의 파일만 내보낸다 |

**AI 전달 (R12)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-AI-01 | Mac | 새 대화에서 AI에게 `house.json`과 `README.md`만 준다. 공간 개수, 문 개수, 가장 긴 벽의 길이를 묻는다 | 세 답이 `house.json`과 일치한다. 쓴 모델과 질문을 기록한다 |
| QA-AI-02 | Mac | 새 대화에서 이미지를 받는 AI에게 `plan.png`만 준다. 문 개수와 가장 긴 벽의 대략적인 길이를 묻는다 | 문 개수가 일치한다. 길이는 축척 막대 기준으로 10% 안이다 |

**범위와 실패 처리 (R1, R13, R15)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-SCOPE-01 | 자동 | `scripts/check-architecture.sh`의 가져오기 검사 | Info.plist에 문서 형식 선언이 없다. 코드에 `fileImporter`, `onOpenURL`, `house.json`을 읽는 디코더가 없다 |
| QA-FREE-01 | 자동과 실기기 | 스크립트로 StoreKit import와 네트워크 호출을 찾는다. 비행기 모드에서 스캔, 저장, 내보내기를 한다 | 결제와 네트워크 코드가 없다. 계정 없이, 네트워크 없이 모든 기능이 동작한다 |
| QA-FAIL-01 | 실기기 | 스캔 도중 `취소`를 누른다. 다른 스캔 도중 앱을 강제 종료한다 | 취소한 스캔은 목록에 없다. 강제 종료한 스캔은 완료된 방만 부분 결과로 표시된다. 어느 쪽도 완료로 표시되지 않는다 |
| QA-E2E-01 | 실기기와 Mac | 새 스캔, 방 세 곳, 문 보정 하나, 저장, 앱 재실행, 전체 묶음 공유, Mac에서 열기를 한 번에 한다 | 중간에 막히는 단계가 없다. Mac에서 연 평면도에 보정한 문의 원호가 있다 |

**랜딩 페이지 (R16)**

| ID | 종류 | 절차 | 기대 결과 |
| --- | --- | --- | --- |
| QA-SITE-01 | 자동 | `scripts/check-site.sh` | `site/index.html`이 하나뿐인 페이지다. `id`가 `use`, `download`, `integrate`인 구역이 있다. `https://github.com/moreal/jipbon` 링크가 있다. 파비콘 선언이 있고 아이콘 파일이 존재한다. 로컬 링크가 모두 실제 파일을 가리킨다 |
| QA-SITE-02 | 자동 | `scripts/check-site.sh`의 외부 요청 검사 | 스크립트, 스타일, 글꼴, 이미지를 외부 주소에서 불러오지 않는다. `apps.apple.com` 링크가 없다 |
| QA-SITE-03 | 자동 | `scripts/check-site.sh`가 `site/examples/read-house.mjs`를 `docs/interchange/examples/one-room.house.json`으로 실행한다 | 예제가 벽 4개, 문 2개를 출력한다. 페이지의 코드 블록이 예제 파일의 내용과 같다 |
| QA-SITE-04 | 브라우저 | 페이지를 너비 1280px와 375px에서 연다. 밝은 모드와 어두운 모드를 각각 본다 | 가로 스크롤이 없다. 다섯 부분이 순서대로 보인다. 아이콘이 보인다. 두 모드 모두 글자를 읽을 수 있다. 콘솔 오류가 없다 |
| QA-SITE-05 | 브라우저 | Lighthouse 접근성 검사를 실행한다 | 접근성 점수가 90점 이상이다 |

## 9. 남아 있는 제품 결정

개발 계획의 기본값은 아래와 같다. 출시 전에 실제 사용 결과에 따라 조정한다.

| 항목 | 현재 상태·권장 기본값 |
| --- | --- |
| 출시 이름 | 미확정. HomePlan과 집본은 후보 기록으로만 유지 |
| 대상 기기 | iOS 17 이상 LiDAR iPhone과 iPad Pro. iPad는 iPhone과 같은 화면을 크기에 맞춰 쓰고, iPad 전용 레이아웃은 후속 (2026-12-15 변경) |
| 집 범위 | 같은 층에서 한 번에 이어 스캔하는 흐름부터 검증 |
| 2D 범위 | 기본 구조와 문 기호를 우선 제공, 상세 치수·면적·CAD 편집은 후속 |
| 저장 | 기기 내 파일 저장, 사용자 선택에 따른 파일 공유 |
| 과금 | 핵심 스캔·확인·저장·내보내기 무료 |
| 교환 프로토콜 이름 | 임시 이름 `house-interchange`. 출시 이름과 함께 확정 |
| 교환 방향 | 확정. 앱에서 밖으로만. 가져오기는 만들지 않음 |
| 웹 꾸미기 환경 | 이 계획의 범위 밖. 교환 문서를 읽는 쪽으로 가정 |
| 3D 형식 | USDZ와 OBJ. glTF는 웹 꾸미기 환경이 필요로 하면 추가 |
| 명세 라이선스 | 미확정. 다른 프로그램이 구현하기 쉬운 허용적 라이선스를 권장 |
| 공개 배포 | 방식과 일정 미확정. 계획 작성과 앱 배포는 별도 단계 |
| 랜딩 페이지 이름 | 저장소 이름을 따라 `Jipbon 집본`을 임시로 쓴다. 출시 이름이 정해지면 바꾼다 |
| 랜딩 페이지 배포 | 미확정. 정적 파일이라 GitHub Pages에 그대로 올릴 수 있다 |
| 서비스로 직접 전송 | 첫 버전은 iOS 공유 시트만 쓴다. 앱이 서비스의 주소로 직접 올리는 기능은 만들지 않는다 |

## 10. 근거와 참고 문서

기술 내용은 Apple 공식 문서를 기준으로 정리했다. 제품 범위, 파일 구성, 인터페이스와 작업 순서는 이 앱을 위한 설계 제안이다. 문서 확인 기준일은 2026-12-13이다.

- **[S1]** [Apple — RoomPlan](https://developer.apple.com/documentation/roomplan): 구조 인식, 기본 스캔 화면, 구조 데이터 출력.
- **[S2]** [Apple — RoomCaptureSession.isSupported](https://developer.apple.com/documentation/roomplan/roomcapturesession/issupported): LiDAR 기반 스캔 지원 여부.
- **[S3]** [Apple — Scanning the rooms of a single structure](https://developer.apple.com/documentation/roomplan/scanning-the-rooms-of-a-single-structure): 연속 AR 세션, 좌표계, 방 병합과 재위치 인식.
- **[S4]** [Apple — CapturedRoom.Surface](https://developer.apple.com/documentation/roomplan/capturedroom/surface): 분류, 크기, 변환 행렬, 부모 식별자 등.
- **[S5]** [Apple — CapturedRoom.Surface.Category.door(isOpen:)](https://developer.apple.com/documentation/roomplan/capturedroom/surface/category-swift.enum/door%28isopen%3A%29): 문과 열림 상태.
- **[S6]** [Apple — Surface.parentIdentifier](https://developer.apple.com/documentation/roomplan/capturedroom/surface/parentidentifier): 선택적 부모 면 정보.
- **[S7]** [Apple — QLPreviewController](https://developer.apple.com/documentation/quicklook/qlpreviewcontroller): USDZ 3D 미리보기.
- **[S8]** [App Store — HomePlan: Floor Plan & Fit](https://apps.apple.com/kr/app/homeplan-floor-plan-fit/id6837942481): 같은 이름과 유사 기능의 기존 앱 사례.
- **[S9]** [Apple — CapturedStructure](https://developer.apple.com/documentation/roomplan/capturedstructure): 병합 결과의 면 배열, 직렬화, USDZ 내보내기.
- **[S10]** [Apple — Create a 3D model of an interior room](https://developer.apple.com/documentation/roomplan/create-a-3d-model-of-an-interior-room-by-guiding-the-user-through-an-ar-experience): 기본 스캔 샘플과 LiDAR 실기기 실행 조건.
- **[S11]** [Apple WWDC22 — Create parametric 3D room scans with RoomPlan](https://developer.apple.com/videos/play/wwdc2022/10127/): 기본 사용법과 거울·유리·조명 등 스캔 조건.
- **[S12]** [Apple — CapturedRoom.USDExportOptions](https://developer.apple.com/documentation/roomplan/capturedroom/usdexportoptions): `parametric`, `mesh`, `model` 출력 옵션.
- **[S13]** [Apple — MDLAsset.canExportFileExtension(_:)](https://developer.apple.com/documentation/modelio/mdlasset/canexportfileextension(_:)): ModelIO의 OBJ·STL 쓰기. glTF는 문서에 없다.
- **[S14]** [Apple — Surface.polygonCorners](https://developer.apple.com/documentation/roomplan/capturedroom/surface/polygoncorners): 높이가 일정하지 않은 벽과 바닥 모양의 다각형. 꼭짓점 순서와 축은 문서에 없다.
- **[S15]** [Apple — CapturedRoom.Section.Label](https://developer.apple.com/documentation/roomplan/capturedroom/section/label-swift.enum): section 종류 여섯 가지.
- **[S16]** [Apple — ARConfiguration.WorldAlignment](https://developer.apple.com/documentation/arkit/arconfiguration/worldalignment-swift.enum): ARKit 세계 좌표의 축과 단위. 이 링크는 이번 개정에서 다시 열어 확인하지 않았다.
