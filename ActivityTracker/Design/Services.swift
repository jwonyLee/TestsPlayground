// MARK: - ActivityTracker 서비스 레이어 설계
// 이 파일은 앱의 비즈니스 로직을 담당하는 서비스들을 정의합니다.

import Foundation
import Combine
import AppKit

// MARK: - 프로토콜 정의

/// 활동 추적 서비스 프로토콜
protocol ActivityTrackingServiceProtocol {
    /// 추적 시작
    func startTracking()

    /// 추적 중지
    func stopTracking()

    /// 현재 활성 앱 정보
    var currentActiveApp: AnyPublisher<ActiveAppInfo?, Never> { get }

    /// 추적 상태
    var isTracking: Bool { get }
}

/// 저장소 프로토콜
protocol ActivityRepositoryProtocol {
    /// 활동 기록 저장
    func saveActivityRecord(_ record: ActivityRecord) async throws

    /// 특정 기간의 활동 기록 조회
    func fetchActivityRecords(from: Date, to: Date) async throws -> [ActivityRecord]

    /// 앱 정보 조회 또는 생성
    func getOrCreateApp(bundleId: String, name: String) async throws -> TrackedApp

    /// 일일 요약 조회 또는 생성
    func getOrCreateDailySummary(for date: Date) async throws -> DailySummary

    /// 모든 추적된 앱 조회
    func fetchAllTrackedApps() async throws -> [TrackedApp]
}

/// 통계 서비스 프로토콜
protocol StatisticsServiceProtocol {
    /// 일일 통계 조회
    func getDailyStatistics(for date: Date) async throws -> DailyStatistics

    /// 주간 통계 조회
    func getWeeklyStatistics(weekOf date: Date) async throws -> WeeklyStatistics

    /// 앱별 사용 시간 조회
    func getAppUsageTime(bundleId: String, from: Date, to: Date) async throws -> TimeInterval

    /// 카테고리별 사용 시간 조회
    func getCategoryUsage(from: Date, to: Date) async throws -> [AppCategory: TimeInterval]
}

// MARK: - 활성 앱 정보 구조체

/// 현재 활성화된 앱 정보
struct ActiveAppInfo: Equatable {
    let bundleIdentifier: String
    let appName: String
    let windowTitle: String?
    let activatedAt: Date

    static func == (lhs: ActiveAppInfo, rhs: ActiveAppInfo) -> Bool {
        return lhs.bundleIdentifier == rhs.bundleIdentifier &&
               lhs.windowTitle == rhs.windowTitle
    }
}

// MARK: - 활동 추적 서비스 구현

/// NSWorkspace를 사용한 활동 추적 서비스
final class ActivityTrackingService: ActivityTrackingServiceProtocol {
    // MARK: - Properties

    private var workspaceObserver: Any?
    private var idleTimer: Timer?
    private var pollingTimer: Timer?

    private let activeAppSubject = CurrentValueSubject<ActiveAppInfo?, Never>(nil)
    private var cancellables = Set<AnyCancellable>()

    private let repository: ActivityRepositoryProtocol
    private let idleThreshold: TimeInterval

    private(set) var isTracking = false
    private var currentRecord: ActivityRecord?

    var currentActiveApp: AnyPublisher<ActiveAppInfo?, Never> {
        activeAppSubject.eraseToAnyPublisher()
    }

    // MARK: - Initialization

    init(repository: ActivityRepositoryProtocol, idleThreshold: TimeInterval = 300) {
        self.repository = repository
        self.idleThreshold = idleThreshold
    }

    // MARK: - Public Methods

    func startTracking() {
        guard !isTracking else { return }
        isTracking = true

        setupWorkspaceObserver()
        setupIdleDetection()
        setupPolling()

        // 현재 활성 앱으로 시작
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            handleAppActivation(frontApp)
        }
    }

    func stopTracking() {
        guard isTracking else { return }
        isTracking = false

        // 현재 기록 종료
        endCurrentSession()

        // 옵저버 정리
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        idleTimer?.invalidate()
        pollingTimer?.invalidate()

        activeAppSubject.send(nil)
    }

    // MARK: - Private Methods

    /// NSWorkspace 앱 전환 감지 설정
    private func setupWorkspaceObserver() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            self?.handleAppActivation(app)
        }
    }

    /// 유휴 상태 감지 설정
    private func setupIdleDetection() {
        // CGEventSource를 사용한 유휴 시간 감지
        idleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.checkIdleState()
        }
    }

    /// 주기적 폴링 설정 (윈도우 제목 변경 감지용)
    private func setupPolling() {
        pollingTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.pollCurrentWindow()
        }
    }

    /// 앱 활성화 처리
    private func handleAppActivation(_ app: NSRunningApplication) {
        guard let bundleId = app.bundleIdentifier,
              let appName = app.localizedName else {
            return
        }

        // 이전 세션 종료
        endCurrentSession()

        // 새 앱 정보 생성
        let windowTitle = getActiveWindowTitle()
        let appInfo = ActiveAppInfo(
            bundleIdentifier: bundleId,
            appName: appName,
            windowTitle: windowTitle,
            activatedAt: Date()
        )

        activeAppSubject.send(appInfo)

        // 새 기록 시작
        Task {
            await startNewSession(bundleId: bundleId, appName: appName, windowTitle: windowTitle)
        }
    }

    /// 새 세션 시작
    private func startNewSession(bundleId: String, appName: String, windowTitle: String?) async {
        do {
            let trackedApp = try await repository.getOrCreateApp(bundleId: bundleId, name: appName)
            let record = ActivityRecord(app: trackedApp, windowTitle: windowTitle)
            currentRecord = record
        } catch {
            print("Failed to start new session: \(error)")
        }
    }

    /// 현재 세션 종료
    private func endCurrentSession() {
        guard let record = currentRecord else { return }
        record.endTime = Date()

        Task {
            try? await repository.saveActivityRecord(record)
        }

        currentRecord = nil
    }

    /// 유휴 상태 확인
    private func checkIdleState() {
        // CGEventSource를 사용하여 마지막 입력 시간 확인
        // 실제 구현에서는 IOKit 또는 CGEventSource 사용
        let idleTime = getSystemIdleTime()

        if idleTime > idleThreshold {
            // 유휴 상태로 전환 - 현재 세션 일시 중지
            endCurrentSession()
            activeAppSubject.send(nil)
        }
    }

    /// 시스템 유휴 시간 조회 (구현 필요)
    private func getSystemIdleTime() -> TimeInterval {
        // IOKit을 사용한 실제 구현 필요
        // 여기서는 placeholder
        return 0
    }

    /// 현재 활성 윈도우 제목 조회
    private func getActiveWindowTitle() -> String? {
        // Accessibility API를 사용한 구현 필요
        // 권한: System Preferences > Privacy > Accessibility
        return nil
    }

    /// 현재 윈도우 폴링
    private func pollCurrentWindow() {
        guard isTracking else { return }

        let newTitle = getActiveWindowTitle()

        if var currentInfo = activeAppSubject.value,
           currentInfo.windowTitle != newTitle {
            // 윈도우 제목이 변경된 경우 업데이트
            currentRecord?.windowTitle = newTitle
        }
    }
}

// MARK: - 통계 데이터 구조체

/// 일일 통계
struct DailyStatistics {
    let date: Date
    let totalActiveTime: TimeInterval
    let appUsage: [AppUsageSummary]
    let categoryUsage: [AppCategory: TimeInterval]
    let hourlyActivity: [Int: TimeInterval]
    let peakHour: Int?
    let mostUsedApp: AppUsageSummary?
}

/// 앱 사용 요약
struct AppUsageSummary: Identifiable {
    var id: String { bundleIdentifier }
    let bundleIdentifier: String
    let appName: String
    let category: AppCategory
    let totalTime: TimeInterval
    let sessionCount: Int
    let percentage: Double
}

/// 주간 통계
struct WeeklyStatistics {
    let weekStartDate: Date
    let weekEndDate: Date
    let totalActiveTime: TimeInterval
    let dailyBreakdown: [Date: TimeInterval]
    let categoryTrend: [AppCategory: [Date: TimeInterval]]
    let topApps: [AppUsageSummary]
    let averageDailyTime: TimeInterval
}

// MARK: - 통계 서비스 구현

final class StatisticsService: StatisticsServiceProtocol {
    private let repository: ActivityRepositoryProtocol

    init(repository: ActivityRepositoryProtocol) {
        self.repository = repository
    }

    func getDailyStatistics(for date: Date) async throws -> DailyStatistics {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        let records = try await repository.fetchActivityRecords(from: startOfDay, to: endOfDay)

        // 앱별 사용 시간 집계
        var appTimes: [String: (name: String, category: AppCategory, time: TimeInterval, sessions: Int)] = [:]

        for record in records {
            guard let app = record.app else { continue }
            let existing = appTimes[app.bundleIdentifier] ?? (app.name, app.category, 0, 0)
            appTimes[app.bundleIdentifier] = (
                existing.name,
                existing.category,
                existing.time + record.duration,
                existing.sessions + 1
            )
        }

        let totalTime = appTimes.values.reduce(0) { $0 + $1.time }

        // 앱 사용 요약 생성
        let appUsage = appTimes.map { bundleId, data in
            AppUsageSummary(
                bundleIdentifier: bundleId,
                appName: data.name,
                category: data.category,
                totalTime: data.time,
                sessionCount: data.sessions,
                percentage: totalTime > 0 ? (data.time / totalTime) * 100 : 0
            )
        }.sorted { $0.totalTime > $1.totalTime }

        // 카테고리별 사용 시간
        var categoryUsage: [AppCategory: TimeInterval] = [:]
        for data in appTimes.values {
            categoryUsage[data.category, default: 0] += data.time
        }

        // 시간대별 활동
        var hourlyActivity: [Int: TimeInterval] = [:]
        for record in records {
            let hour = calendar.component(.hour, from: record.startTime)
            hourlyActivity[hour, default: 0] += record.duration
        }

        // 피크 시간
        let peakHour = hourlyActivity.max { $0.value < $1.value }?.key

        return DailyStatistics(
            date: date,
            totalActiveTime: totalTime,
            appUsage: appUsage,
            categoryUsage: categoryUsage,
            hourlyActivity: hourlyActivity,
            peakHour: peakHour,
            mostUsedApp: appUsage.first
        )
    }

    func getWeeklyStatistics(weekOf date: Date) async throws -> WeeklyStatistics {
        let calendar = Calendar.current
        let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date))!
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart)!

        let records = try await repository.fetchActivityRecords(from: weekStart, to: weekEnd)

        // 일별 집계
        var dailyBreakdown: [Date: TimeInterval] = [:]
        var categoryTrend: [AppCategory: [Date: TimeInterval]] = [:]
        var appTimes: [String: (name: String, category: AppCategory, time: TimeInterval, sessions: Int)] = [:]

        for record in records {
            guard let app = record.app else { continue }

            let day = calendar.startOfDay(for: record.startTime)

            // 일별 총합
            dailyBreakdown[day, default: 0] += record.duration

            // 카테고리별 트렌드
            if categoryTrend[app.category] == nil {
                categoryTrend[app.category] = [:]
            }
            categoryTrend[app.category]![day, default: 0] += record.duration

            // 앱별 집계
            let existing = appTimes[app.bundleIdentifier] ?? (app.name, app.category, 0, 0)
            appTimes[app.bundleIdentifier] = (
                existing.name,
                existing.category,
                existing.time + record.duration,
                existing.sessions + 1
            )
        }

        let totalTime = dailyBreakdown.values.reduce(0, +)
        let activeDays = dailyBreakdown.count

        let topApps = appTimes.map { bundleId, data in
            AppUsageSummary(
                bundleIdentifier: bundleId,
                appName: data.name,
                category: data.category,
                totalTime: data.time,
                sessionCount: data.sessions,
                percentage: totalTime > 0 ? (data.time / totalTime) * 100 : 0
            )
        }.sorted { $0.totalTime > $1.totalTime }
         .prefix(10)

        return WeeklyStatistics(
            weekStartDate: weekStart,
            weekEndDate: weekEnd,
            totalActiveTime: totalTime,
            dailyBreakdown: dailyBreakdown,
            categoryTrend: categoryTrend,
            topApps: Array(topApps),
            averageDailyTime: activeDays > 0 ? totalTime / Double(activeDays) : 0
        )
    }

    func getAppUsageTime(bundleId: String, from: Date, to: Date) async throws -> TimeInterval {
        let records = try await repository.fetchActivityRecords(from: from, to: to)
        return records
            .filter { $0.app?.bundleIdentifier == bundleId }
            .reduce(0) { $0 + $1.duration }
    }

    func getCategoryUsage(from: Date, to: Date) async throws -> [AppCategory: TimeInterval] {
        let records = try await repository.fetchActivityRecords(from: from, to: to)
        var usage: [AppCategory: TimeInterval] = [:]

        for record in records {
            guard let category = record.app?.category else { continue }
            usage[category, default: 0] += record.duration
        }

        return usage
    }
}

// MARK: - 알림 서비스

/// 알림 관리 서비스
final class NotificationService {
    private let settings: NotificationSettings

    init(settings: NotificationSettings) {
        self.settings = settings
    }

    /// 목표 달성 알림
    func notifyGoalReached(goal: UsageGoal, currentTime: TimeInterval) {
        guard settings.goalReachedEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "사용 목표 달성"
        content.body = "\(goal.name): \(formatTime(currentTime)) 사용"
        content.sound = .default

        scheduleNotification(content: content, identifier: "goal-\(goal.id)")
    }

    /// 시간당 리마인더
    func notifyHourlyReminder(totalTime: TimeInterval) {
        guard settings.hourlyReminderEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "시간별 사용 알림"
        content.body = "오늘 총 \(formatTime(totalTime)) 사용했습니다"
        content.sound = .default

        scheduleNotification(content: content, identifier: "hourly-reminder")
    }

    private func scheduleNotification(content: UNMutableNotificationContent, identifier: String) {
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil // 즉시 표시
        )

        UNUserNotificationCenter.current().add(request)
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60

        if hours > 0 {
            return "\(hours)시간 \(minutes)분"
        } else {
            return "\(minutes)분"
        }
    }
}

// MARK: - 데이터 내보내기 서비스

/// 데이터 내보내기 형식
enum ExportFormat {
    case csv
    case json
}

/// 데이터 내보내기 서비스
final class DataExportService {
    private let repository: ActivityRepositoryProtocol

    init(repository: ActivityRepositoryProtocol) {
        self.repository = repository
    }

    /// 기간별 데이터 내보내기
    func exportData(from: Date, to: Date, format: ExportFormat) async throws -> Data {
        let records = try await repository.fetchActivityRecords(from: from, to: to)

        switch format {
        case .csv:
            return exportToCSV(records: records)
        case .json:
            return try exportToJSON(records: records)
        }
    }

    private func exportToCSV(records: [ActivityRecord]) -> Data {
        var csv = "Date,App Name,Bundle ID,Category,Start Time,End Time,Duration (seconds),Window Title\n"

        let dateFormatter = ISO8601DateFormatter()

        for record in records {
            let startTime = dateFormatter.string(from: record.startTime)
            let endTime = record.endTime.map { dateFormatter.string(from: $0) } ?? "ongoing"
            let appName = record.app?.name ?? "Unknown"
            let bundleId = record.app?.bundleIdentifier ?? "Unknown"
            let category = record.app?.category.rawValue ?? "기타"
            let windowTitle = record.windowTitle?.replacingOccurrences(of: ",", with: ";") ?? ""

            csv += "\(startTime),\(appName),\(bundleId),\(category),\(startTime),\(endTime),\(Int(record.duration)),\(windowTitle)\n"
        }

        return csv.data(using: .utf8) ?? Data()
    }

    private func exportToJSON(records: [ActivityRecord]) throws -> Data {
        struct ExportRecord: Codable {
            let appName: String
            let bundleIdentifier: String
            let category: String
            let startTime: Date
            let endTime: Date?
            let duration: TimeInterval
            let windowTitle: String?
        }

        let exportRecords = records.map { record in
            ExportRecord(
                appName: record.app?.name ?? "Unknown",
                bundleIdentifier: record.app?.bundleIdentifier ?? "Unknown",
                category: record.app?.category.rawValue ?? "기타",
                startTime: record.startTime,
                endTime: record.endTime,
                duration: record.duration,
                windowTitle: record.windowTitle
            )
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        return try encoder.encode(exportRecords)
    }
}

// MARK: - 앱 카테고리 자동 분류 서비스

/// 앱 카테고리 자동 분류
final class AppCategorizationService {
    /// 알려진 앱의 카테고리 매핑
    private let knownApps: [String: AppCategory] = [
        // 생산성
        "com.apple.Notes": .productivity,
        "com.apple.Pages": .productivity,
        "com.apple.Numbers": .productivity,
        "com.apple.Keynote": .productivity,
        "com.microsoft.Word": .productivity,
        "com.microsoft.Excel": .productivity,
        "com.microsoft.PowerPoint": .productivity,
        "com.notion.id": .productivity,

        // 개발
        "com.apple.dt.Xcode": .development,
        "com.microsoft.VSCode": .development,
        "com.sublimetext.4": .development,
        "com.jetbrains.intellij": .development,
        "com.apple.Terminal": .development,
        "com.googlecode.iterm2": .development,

        // 소셜
        "com.kakao.KakaoTalkMac": .social,
        "com.tinyspeck.slackmacgap": .social,
        "com.hnc.Discord": .social,
        "com.facebook.Messenger": .social,

        // 커뮤니케이션
        "com.apple.mail": .communication,
        "com.microsoft.Outlook": .communication,
        "us.zoom.xos": .communication,
        "com.microsoft.teams2": .communication,

        // 브라우징
        "com.apple.Safari": .browsing,
        "com.google.Chrome": .browsing,
        "org.mozilla.firefox": .browsing,
        "com.microsoft.edgemac": .browsing,

        // 엔터테인먼트
        "com.apple.Music": .entertainment,
        "com.spotify.client": .entertainment,
        "com.apple.TV": .entertainment,
        "com.netflix.Netflix": .entertainment,

        // 유틸리티
        "com.apple.finder": .utilities,
        "com.apple.systempreferences": .utilities,
        "com.apple.calculator": .utilities,
        "com.apple.Preview": .utilities,
    ]

    /// 앱의 카테고리 추론
    func categorize(bundleId: String, appName: String) -> AppCategory {
        // 알려진 앱 확인
        if let category = knownApps[bundleId] {
            return category
        }

        // 앱 이름 기반 휴리스틱
        let lowercaseName = appName.lowercased()

        if lowercaseName.contains("code") || lowercaseName.contains("studio") ||
           lowercaseName.contains("editor") || lowercaseName.contains("terminal") {
            return .development
        }

        if lowercaseName.contains("mail") || lowercaseName.contains("outlook") {
            return .communication
        }

        if lowercaseName.contains("slack") || lowercaseName.contains("discord") ||
           lowercaseName.contains("chat") || lowercaseName.contains("message") {
            return .social
        }

        if lowercaseName.contains("safari") || lowercaseName.contains("chrome") ||
           lowercaseName.contains("firefox") || lowercaseName.contains("browser") {
            return .browsing
        }

        if lowercaseName.contains("music") || lowercaseName.contains("video") ||
           lowercaseName.contains("player") || lowercaseName.contains("game") {
            return .entertainment
        }

        return .other
    }
}

// 필요한 import 추가
import UserNotifications
