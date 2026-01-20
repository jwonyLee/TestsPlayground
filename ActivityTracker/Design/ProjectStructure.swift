// MARK: - ActivityTracker 프로젝트 구조 설계
// 이 파일은 전체 프로젝트의 폴더 구조를 정의합니다.

/*
 ActivityTracker/
 ├── App/
 │   ├── ActivityTrackerApp.swift          # @main 앱 진입점
 │   ├── AppState.swift                    # 전역 상태 관리
 │   └── AppDelegate.swift                 # NSApplicationDelegate (필요시)
 │
 ├── Models/
 │   ├── TrackedApp.swift                  # 추적되는 앱 모델
 │   ├── ActivityRecord.swift              # 활동 기록 모델
 │   ├── DailySummary.swift                # 일일 요약 모델
 │   ├── UsageGoal.swift                   # 사용 목표 모델
 │   ├── AppCategory.swift                 # 앱 카테고리 열거형
 │   └── AppSettings.swift                 # 앱 설정 모델
 │
 ├── Services/
 │   ├── Tracking/
 │   │   ├── ActivityTrackingService.swift # 활동 추적 핵심 서비스
 │   │   ├── IdleDetectionService.swift    # 유휴 상태 감지
 │   │   └── WindowTrackingService.swift   # 윈도우 제목 추적
 │   │
 │   ├── Data/
 │   │   ├── ActivityRepository.swift      # 데이터 저장소 프로토콜
 │   │   ├── SwiftDataRepository.swift     # SwiftData 구현
 │   │   └── DataMigrationService.swift    # 데이터 마이그레이션
 │   │
 │   ├── Statistics/
 │   │   ├── StatisticsService.swift       # 통계 계산 서비스
 │   │   └── StatisticsModels.swift        # 통계 관련 데이터 구조
 │   │
 │   ├── Notifications/
 │   │   └── NotificationService.swift     # 알림 관리
 │   │
 │   ├── Export/
 │   │   └── DataExportService.swift       # 데이터 내보내기
 │   │
 │   └── Categorization/
 │       └── AppCategorizationService.swift # 앱 자동 분류
 │
 ├── Views/
 │   ├── MenuBar/
 │   │   ├── MenuBarView.swift             # 메뉴바 팝오버
 │   │   ├── MenuBarLabel.swift            # 메뉴바 라벨
 │   │   └── Components/
 │   │       ├── CurrentStatusHeader.swift
 │   │       ├── TodaySummarySection.swift
 │   │       └── TopAppsSection.swift
 │   │
 │   ├── Dashboard/
 │   │   ├── DashboardView.swift           # 메인 대시보드
 │   │   ├── DashboardSidebar.swift        # 사이드바
 │   │   ├── TodayView.swift               # 오늘 탭
 │   │   ├── WeeklyView.swift              # 주간 탭
 │   │   ├── AppsView.swift                # 앱 관리 탭
 │   │   ├── CategoriesView.swift          # 카테고리 탭
 │   │   ├── GoalsView.swift               # 목표 탭
 │   │   └── Components/
 │   │       ├── SummaryCard.swift
 │   │       ├── HourlyActivityChart.swift
 │   │       ├── CategoryUsageChart.swift
 │   │       ├── DetailedAppRow.swift
 │   │       └── StatItem.swift
 │   │
 │   ├── Settings/
 │   │   ├── SettingsView.swift            # 설정 메인
 │   │   ├── GeneralSettingsView.swift
 │   │   ├── NotificationSettingsView.swift
 │   │   ├── DataManagementView.swift
 │   │   └── PermissionsView.swift
 │   │
 │   └── Shared/
 │       ├── TimeFormatters.swift          # 시간 포맷팅 유틸
 │       └── CategoryColorExtension.swift  # 카테고리 색상
 │
 ├── ViewModels/
 │   ├── MenuBarViewModel.swift            # 메뉴바 ViewModel
 │   ├── DashboardViewModel.swift          # 대시보드 ViewModel
 │   ├── TodayViewModel.swift              # 오늘 뷰 ViewModel
 │   ├── WeeklyViewModel.swift             # 주간 뷰 ViewModel
 │   ├── AppsViewModel.swift               # 앱 관리 ViewModel
 │   └── GoalsViewModel.swift              # 목표 ViewModel
 │
 ├── Utilities/
 │   ├── Extensions/
 │   │   ├── Date+Extensions.swift
 │   │   ├── TimeInterval+Extensions.swift
 │   │   └── Color+Extensions.swift
 │   │
 │   ├── Helpers/
 │   │   ├── AccessibilityHelper.swift     # 접근성 권한 헬퍼
 │   │   ├── LaunchAtLoginHelper.swift     # 로그인 시 시작 헬퍼
 │   │   └── AppIconHelper.swift           # 앱 아이콘 로드
 │   │
 │   └── Constants/
 │       └── AppConstants.swift            # 상수 정의
 │
 ├── Resources/
 │   ├── Assets.xcassets/                  # 이미지 에셋
 │   ├── Localizable.strings               # 다국어 지원
 │   └── Info.plist                        # 앱 설정
 │
 └── Design/                               # 설계 문서 (현재 폴더)
     ├── Models.swift
     ├── Services.swift
     ├── Views.swift
     └── ProjectStructure.swift
*/

// MARK: - 필수 시스템 권한

/*
 Info.plist에 추가해야 할 권한:

 1. 접근성 (Accessibility)
    - 윈도우 제목 추적에 필요
    - NSAppleEventsUsageDescription

 2. 로그인 시 시작
    - com.apple.servicemanagement
    - SMAppService 사용

 3. 알림 권한
    - UNUserNotificationCenter
*/

// MARK: - 기술 스택 요약

/*
 ┌─────────────────────────────────────────────────────────────┐
 │                      기술 스택                               │
 ├─────────────────────────────────────────────────────────────┤
 │  UI Framework      │ SwiftUI 5.0                            │
 │  Data Persistence  │ SwiftData                              │
 │  Charts            │ Swift Charts                           │
 │  Reactive          │ Combine + @Observable                  │
 │  Architecture      │ MVVM + Clean Architecture              │
 │  Minimum Target    │ macOS 14.0 (Sonoma)                    │
 └─────────────────────────────────────────────────────────────┘
*/

// MARK: - 핵심 API 사용

/*
 1. NSWorkspace
    - 앱 전환 감지: didActivateApplicationNotification
    - 현재 앱 정보: frontmostApplication
    - 앱 아이콘 로드: icon(forFile:)

 2. Accessibility API (AXUIElement)
    - 현재 윈도우 제목 조회
    - AXIsProcessTrusted() 권한 확인

 3. IOKit / CGEventSource
    - 시스템 유휴 시간 감지
    - 마지막 입력 이벤트 시간

 4. SwiftData
    - @Model 매크로로 데이터 모델 정의
    - @Query로 데이터 조회
    - ModelContainer로 데이터 저장소 관리

 5. MenuBarExtra (SwiftUI)
    - 메뉴바 앱 구현
    - .menuBarExtraStyle(.window) 스타일

 6. UserNotifications
    - 로컬 알림 스케줄링
    - 목표 달성 알림
*/

// MARK: - 구현 우선순위

/*
 Phase 1: MVP (핵심 기능)
 ├── ✅ 앱 전환 추적 (NSWorkspace)
 ├── ✅ 기본 데이터 저장 (SwiftData)
 ├── ✅ 메뉴바 UI
 └── ✅ 오늘의 통계 뷰

 Phase 2: 향상
 ├── 윈도우 제목 추적 (Accessibility)
 ├── 유휴 상태 감지
 ├── 카테고리 자동 분류
 └── 주간/월간 통계

 Phase 3: 고급 기능
 ├── 사용 목표 설정
 ├── 알림 시스템
 ├── 데이터 내보내기
 └── 앱 차단 기능

 Phase 4: 완성도
 ├── 다국어 지원
 ├── 다크/라이트 모드
 ├── 위젯 지원 (macOS Widget)
 └── iCloud 동기화
*/

// MARK: - 의존성

/*
 Package.swift 또는 Xcode에서 추가할 패키지:

 // 필수 없음 - 모두 Apple 기본 프레임워크 사용

 선택적 패키지:
 - LaunchAtLogin (Sindre Sorhus): 로그인 시 시작 간편 구현
   https://github.com/sindresorhus/LaunchAtLogin
*/
