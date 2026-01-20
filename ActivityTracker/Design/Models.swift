// MARK: - ActivityTracker 데이터 모델 설계
// 이 파일은 앱의 핵심 데이터 모델을 정의합니다.

import Foundation
import SwiftData

// MARK: - 앱 카테고리 열거형

/// 앱을 분류하기 위한 카테고리
enum AppCategory: String, Codable, CaseIterable {
    case productivity = "생산성"           // Xcode, VS Code, Office 등
    case entertainment = "엔터테인먼트"    // Netflix, YouTube, 게임 등
    case social = "소셜"                   // 카카오톡, Slack, Discord 등
    case development = "개발"              // 터미널, 에디터, IDE 등
    case browsing = "웹 브라우징"          // Safari, Chrome 등
    case communication = "커뮤니케이션"    // Mail, Zoom, Teams 등
    case utilities = "유틸리티"            // Finder, 설정, 계산기 등
    case other = "기타"

    var icon: String {
        switch self {
        case .productivity: return "briefcase.fill"
        case .entertainment: return "play.circle.fill"
        case .social: return "person.2.fill"
        case .development: return "chevron.left.forwardslash.chevron.right"
        case .browsing: return "globe"
        case .communication: return "message.fill"
        case .utilities: return "gearshape.fill"
        case .other: return "square.grid.2x2.fill"
        }
    }

    var color: String {
        switch self {
        case .productivity: return "blue"
        case .entertainment: return "purple"
        case .social: return "green"
        case .development: return "orange"
        case .browsing: return "cyan"
        case .communication: return "indigo"
        case .utilities: return "gray"
        case .other: return "secondary"
        }
    }
}

// MARK: - 앱 정보 모델

/// 추적되는 앱의 기본 정보
@Model
final class TrackedApp {
    /// 앱의 Bundle Identifier (고유 식별자)
    @Attribute(.unique) var bundleIdentifier: String

    /// 앱 이름
    var name: String

    /// 앱 카테고리
    var category: AppCategory

    /// 앱 아이콘 경로 (캐시용)
    var iconPath: String?

    /// 이 앱의 활동 기록들
    @Relationship(deleteRule: .cascade, inverse: \ActivityRecord.app)
    var activityRecords: [ActivityRecord]

    /// 이 앱이 차단되었는지 여부
    var isBlocked: Bool

    /// 일일 사용 제한 시간 (초 단위, nil이면 제한 없음)
    var dailyLimit: TimeInterval?

    init(
        bundleIdentifier: String,
        name: String,
        category: AppCategory = .other,
        iconPath: String? = nil,
        isBlocked: Bool = false,
        dailyLimit: TimeInterval? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.category = category
        self.iconPath = iconPath
        self.activityRecords = []
        self.isBlocked = isBlocked
        self.dailyLimit = dailyLimit
    }
}

// MARK: - 활동 기록 모델

/// 개별 앱 사용 세션 기록
@Model
final class ActivityRecord {
    /// 고유 식별자
    var id: UUID

    /// 연결된 앱
    var app: TrackedApp?

    /// 세션 시작 시간
    var startTime: Date

    /// 세션 종료 시간 (nil이면 현재 진행 중)
    var endTime: Date?

    /// 활성 윈도우 제목 (선택적)
    var windowTitle: String?

    /// 계산된 사용 시간 (초)
    var duration: TimeInterval {
        let end = endTime ?? Date()
        return end.timeIntervalSince(startTime)
    }

    init(
        app: TrackedApp,
        startTime: Date = Date(),
        endTime: Date? = nil,
        windowTitle: String? = nil
    ) {
        self.id = UUID()
        self.app = app
        self.startTime = startTime
        self.endTime = endTime
        self.windowTitle = windowTitle
    }
}

// MARK: - 일일 요약 모델

/// 일별 사용 통계 요약
@Model
final class DailySummary {
    /// 요약 날짜 (시간 제외)
    @Attribute(.unique) var date: Date

    /// 총 활성 시간 (초)
    var totalActiveTime: TimeInterval

    /// 가장 많이 사용한 앱 Bundle ID
    var mostUsedAppId: String?

    /// 카테고리별 사용 시간 (JSON으로 저장)
    var categoryUsageData: Data?

    /// 시간대별 활동 데이터 (0-23시, JSON으로 저장)
    var hourlyActivityData: Data?

    init(date: Date) {
        self.date = Calendar.current.startOfDay(for: date)
        self.totalActiveTime = 0
    }

    /// 카테고리별 사용 시간 딕셔너리
    var categoryUsage: [AppCategory: TimeInterval] {
        get {
            guard let data = categoryUsageData,
                  let dict = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else {
                return [:]
            }
            return dict.reduce(into: [:]) { result, pair in
                if let category = AppCategory(rawValue: pair.key) {
                    result[category] = pair.value
                }
            }
        }
        set {
            let dict = newValue.reduce(into: [String: TimeInterval]()) { result, pair in
                result[pair.key.rawValue] = pair.value
            }
            categoryUsageData = try? JSONEncoder().encode(dict)
        }
    }

    /// 시간대별 활동 (0-23시)
    var hourlyActivity: [Int: TimeInterval] {
        get {
            guard let data = hourlyActivityData,
                  let dict = try? JSONDecoder().decode([Int: TimeInterval].self, from: data) else {
                return [:]
            }
            return dict
        }
        set {
            hourlyActivityData = try? JSONEncoder().encode(newValue)
        }
    }
}

// MARK: - 사용 목표 모델

/// 사용자가 설정한 사용 목표
@Model
final class UsageGoal {
    /// 고유 식별자
    var id: UUID

    /// 목표 이름
    var name: String

    /// 목표 타입
    var goalType: GoalType

    /// 목표 시간 (초)
    var targetTime: TimeInterval

    /// 적용 대상 (앱 Bundle ID 또는 카테고리)
    var targetIdentifier: String

    /// 활성화 여부
    var isEnabled: Bool

    /// 알림 활성화 여부
    var notificationEnabled: Bool

    init(
        name: String,
        goalType: GoalType,
        targetTime: TimeInterval,
        targetIdentifier: String,
        isEnabled: Bool = true,
        notificationEnabled: Bool = true
    ) {
        self.id = UUID()
        self.name = name
        self.goalType = goalType
        self.targetTime = targetTime
        self.targetIdentifier = targetIdentifier
        self.isEnabled = isEnabled
        self.notificationEnabled = notificationEnabled
    }
}

/// 목표 타입
enum GoalType: String, Codable {
    case limitApp = "앱 제한"              // 특정 앱 사용 시간 제한
    case limitCategory = "카테고리 제한"    // 특정 카테고리 사용 시간 제한
    case minimumApp = "앱 최소 사용"        // 특정 앱 최소 사용 목표
    case minimumCategory = "카테고리 최소"  // 특정 카테고리 최소 사용 목표
    case totalLimit = "총 사용 제한"        // 일일 총 사용 시간 제한
}

// MARK: - 설정 모델

/// 앱 설정
struct AppSettings: Codable {
    /// 추적 활성화 여부
    var isTrackingEnabled: Bool = true

    /// 로그인 시 자동 시작
    var launchAtLogin: Bool = false

    /// 유휴 시간 감지 임계값 (초)
    var idleThreshold: TimeInterval = 300 // 5분

    /// 데이터 보관 기간 (일)
    var dataRetentionDays: Int = 90

    /// 윈도우 제목 추적 여부
    var trackWindowTitles: Bool = true

    /// 메뉴바 표시 형식
    var menuBarDisplayMode: MenuBarDisplayMode = .currentApp

    /// 알림 설정
    var notificationSettings: NotificationSettings = NotificationSettings()
}

/// 메뉴바 표시 모드
enum MenuBarDisplayMode: String, Codable, CaseIterable {
    case icon = "아이콘만"
    case currentApp = "현재 앱"
    case todayTotal = "오늘 총 시간"
    case hidden = "숨김"
}

/// 알림 설정
struct NotificationSettings: Codable {
    var goalReachedEnabled: Bool = true
    var hourlyReminderEnabled: Bool = false
    var dailySummaryEnabled: Bool = true
    var dailySummaryTime: Date = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: Date())!
}
