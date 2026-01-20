// MARK: - ActivityTracker UI/View 설계
// 이 파일은 SwiftUI 뷰 구조와 ViewModel을 정의합니다.

import SwiftUI
import Charts
import Combine

// MARK: - 앱 진입점

/// 메인 앱 구조
@main
struct ActivityTrackerApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        // 메뉴바 앱으로 동작
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appState)
        } label: {
            MenuBarLabel()
                .environmentObject(appState)
        }
        .menuBarExtraStyle(.window)

        // 설정 윈도우
        Settings {
            SettingsView()
                .environmentObject(appState)
        }

        // 대시보드 윈도우
        Window("ActivityTracker", id: "dashboard") {
            DashboardView()
                .environmentObject(appState)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 900, height: 600)
    }
}

// MARK: - 앱 상태 관리

/// 전역 앱 상태
@MainActor
final class AppState: ObservableObject {
    // MARK: - Published Properties

    @Published var isTracking: Bool = true
    @Published var currentApp: ActiveAppInfo?
    @Published var todayTotalTime: TimeInterval = 0
    @Published var todayStats: DailyStatistics?

    // MARK: - Services

    private let trackingService: ActivityTrackingServiceProtocol
    private let statisticsService: StatisticsServiceProtocol
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization

    init() {
        // 실제 구현에서는 DI 컨테이너에서 주입
        let repository = SwiftDataActivityRepository()
        self.trackingService = ActivityTrackingService(repository: repository)
        self.statisticsService = StatisticsService(repository: repository)

        setupBindings()
        loadTodayStats()
    }

    // MARK: - Public Methods

    func toggleTracking() {
        isTracking.toggle()
        if isTracking {
            trackingService.startTracking()
        } else {
            trackingService.stopTracking()
        }
    }

    func refreshStats() {
        loadTodayStats()
    }

    // MARK: - Private Methods

    private func setupBindings() {
        trackingService.currentActiveApp
            .receive(on: DispatchQueue.main)
            .assign(to: &$currentApp)
    }

    private func loadTodayStats() {
        Task {
            do {
                let stats = try await statisticsService.getDailyStatistics(for: Date())
                self.todayStats = stats
                self.todayTotalTime = stats.totalActiveTime
            } catch {
                print("Failed to load today's stats: \(error)")
            }
        }
    }
}

// MARK: - 메뉴바 뷰

/// 메뉴바 라벨 (아이콘 또는 시간 표시)
struct MenuBarLabel: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: appState.isTracking ? "clock.fill" : "clock")
            Text(formatTime(appState.todayTotalTime))
                .font(.system(.caption, design: .monospaced))
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        return String(format: "%d:%02d", hours, minutes)
    }
}

/// 메뉴바 팝오버 뷰
struct MenuBarView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.openWindow) var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 현재 상태 헤더
            CurrentStatusHeader()

            Divider()

            // 오늘의 요약
            TodaySummarySection()

            Divider()

            // 상위 앱 목록
            TopAppsSection()

            Divider()

            // 액션 버튼들
            ActionButtonsSection(openDashboard: {
                openWindow(id: "dashboard")
            })
        }
        .padding()
        .frame(width: 300)
    }
}

/// 현재 상태 헤더
struct CurrentStatusHeader: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("현재 활동")
                    .font(.headline)

                if let currentApp = appState.currentApp {
                    HStack(spacing: 8) {
                        // 앱 아이콘 (실제 구현에서는 NSWorkspace에서 가져옴)
                        Image(systemName: "app.fill")
                            .foregroundColor(.accentColor)

                        Text(currentApp.appName)
                            .font(.subheadline)
                    }
                } else {
                    Text("추적 중...")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // 추적 토글
            Button(action: {
                appState.toggleTracking()
            }) {
                Image(systemName: appState.isTracking ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
        }
    }
}

/// 오늘의 요약 섹션
struct TodaySummarySection: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("오늘의 요약")
                .font(.subheadline)
                .foregroundColor(.secondary)

            HStack(spacing: 20) {
                StatItem(
                    icon: "clock.fill",
                    value: formatTime(appState.todayTotalTime),
                    label: "총 시간"
                )

                if let stats = appState.todayStats {
                    StatItem(
                        icon: "app.badge.fill",
                        value: "\(stats.appUsage.count)",
                        label: "사용 앱"
                    )
                }
            }
        }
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

/// 통계 아이템
struct StatItem: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .foregroundColor(.accentColor)
                Text(value)
                    .font(.headline)
            }
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

/// 상위 앱 섹션
struct TopAppsSection: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("오늘 가장 많이 사용")
                .font(.subheadline)
                .foregroundColor(.secondary)

            if let stats = appState.todayStats {
                ForEach(stats.appUsage.prefix(3)) { app in
                    AppUsageRow(app: app, totalTime: stats.totalActiveTime)
                }
            } else {
                Text("데이터 로딩 중...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

/// 앱 사용량 행
struct AppUsageRow: View {
    let app: AppUsageSummary
    let totalTime: TimeInterval

    var body: some View {
        HStack {
            // 앱 아이콘
            Image(systemName: app.category.icon)
                .frame(width: 20)
                .foregroundColor(Color(app.category.color))

            Text(app.appName)
                .font(.caption)
                .lineLimit(1)

            Spacer()

            Text(formatTime(app.totalTime))
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

/// 액션 버튼 섹션
struct ActionButtonsSection: View {
    let openDashboard: () -> Void

    var body: some View {
        HStack {
            Button("대시보드 열기") {
                openDashboard()
            }

            Spacer()

            Button("종료") {
                NSApplication.shared.terminate(nil)
            }
            .foregroundColor(.red)
        }
        .font(.caption)
    }
}

// MARK: - 대시보드 뷰

/// 메인 대시보드
struct DashboardView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab: DashboardTab = .today
    @State private var selectedDateRange: DateRange = .today

    var body: some View {
        NavigationSplitView {
            // 사이드바
            DashboardSidebar(selectedTab: $selectedTab)
        } detail: {
            // 메인 컨텐츠
            Group {
                switch selectedTab {
                case .today:
                    TodayView()
                case .weekly:
                    WeeklyView()
                case .apps:
                    AppsView()
                case .categories:
                    CategoriesView()
                case .goals:
                    GoalsView()
                }
            }
            .frame(minWidth: 600)
        }
        .navigationSplitViewStyle(.balanced)
    }
}

/// 대시보드 탭
enum DashboardTab: String, CaseIterable {
    case today = "오늘"
    case weekly = "주간"
    case apps = "앱"
    case categories = "카테고리"
    case goals = "목표"

    var icon: String {
        switch self {
        case .today: return "calendar"
        case .weekly: return "chart.bar.fill"
        case .apps: return "app.badge.fill"
        case .categories: return "folder.fill"
        case .goals: return "target"
        }
    }
}

/// 날짜 범위
enum DateRange {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case thisMonth
    case custom(from: Date, to: Date)
}

/// 대시보드 사이드바
struct DashboardSidebar: View {
    @Binding var selectedTab: DashboardTab

    var body: some View {
        List(DashboardTab.allCases, id: \.self, selection: $selectedTab) { tab in
            Label(tab.rawValue, systemImage: tab.icon)
        }
        .listStyle(.sidebar)
        .navigationTitle("ActivityTracker")
    }
}

/// 오늘 뷰
struct TodayView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // 헤더
                TodayHeader()

                // 요약 카드들
                SummaryCards()

                // 시간대별 활동 차트
                HourlyActivityChart()

                // 카테고리별 사용량
                CategoryUsageChart()

                // 상세 앱 목록
                DetailedAppList()
            }
            .padding()
        }
        .navigationTitle("오늘의 활동")
    }
}

/// 오늘 헤더
struct TodayHeader: View {
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(Date(), style: .date)
                    .font(.title2)
                    .fontWeight(.bold)

                Text("오늘의 활동을 확인하세요")
                    .foregroundColor(.secondary)
            }

            Spacer()

            // 날짜 네비게이션
            HStack(spacing: 8) {
                Button(action: {}) {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.bordered)

                Button("오늘") {}
                    .buttonStyle(.borderedProminent)

                Button(action: {}) {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.bordered)
                .disabled(true)
            }
        }
    }
}

/// 요약 카드들
struct SummaryCards: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 16) {
            SummaryCard(
                title: "총 사용 시간",
                value: formatTime(appState.todayTotalTime),
                icon: "clock.fill",
                color: .blue
            )

            SummaryCard(
                title: "사용한 앱",
                value: "\(appState.todayStats?.appUsage.count ?? 0)개",
                icon: "app.badge.fill",
                color: .green
            )

            SummaryCard(
                title: "가장 많이 사용",
                value: appState.todayStats?.mostUsedApp?.appName ?? "-",
                icon: "star.fill",
                color: .orange
            )

            SummaryCard(
                title: "피크 시간",
                value: formatPeakHour(appState.todayStats?.peakHour),
                icon: "chart.line.uptrend.xyaxis",
                color: .purple
            )
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        return "\(hours)시간 \(minutes)분"
    }

    private func formatPeakHour(_ hour: Int?) -> String {
        guard let hour = hour else { return "-" }
        return "\(hour):00 - \(hour + 1):00"
    }
}

/// 요약 카드
struct SummaryCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(color)
                Spacer()
            }

            Text(value)
                .font(.title2)
                .fontWeight(.bold)

            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }
}

/// 시간대별 활동 차트
struct HourlyActivityChart: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("시간대별 활동")
                .font(.headline)

            if let stats = appState.todayStats {
                Chart {
                    ForEach(0..<24, id: \.self) { hour in
                        BarMark(
                            x: .value("시간", hour),
                            y: .value("사용 시간", (stats.hourlyActivity[hour] ?? 0) / 60)
                        )
                        .foregroundStyle(.blue.gradient)
                    }
                }
                .frame(height: 200)
                .chartXAxisLabel("시간")
                .chartYAxisLabel("분")
            } else {
                ProgressView()
                    .frame(height: 200)
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }
}

/// 카테고리별 사용량 차트
struct CategoryUsageChart: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("카테고리별 사용량")
                .font(.headline)

            if let stats = appState.todayStats {
                HStack(spacing: 24) {
                    // 도넛 차트
                    Chart(Array(stats.categoryUsage), id: \.key) { category, time in
                        SectorMark(
                            angle: .value("시간", time),
                            innerRadius: .ratio(0.5)
                        )
                        .foregroundStyle(by: .value("카테고리", category.rawValue))
                    }
                    .frame(width: 200, height: 200)

                    // 범례
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(stats.categoryUsage.sorted { $0.value > $1.value }), id: \.key) { category, time in
                            HStack {
                                Circle()
                                    .fill(Color(category.color))
                                    .frame(width: 8, height: 8)
                                Text(category.rawValue)
                                    .font(.caption)
                                Spacer()
                                Text(formatTime(time))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ProgressView()
                    .frame(height: 200)
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

/// 상세 앱 목록
struct DetailedAppList: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("사용한 앱")
                    .font(.headline)

                Spacer()

                Button("모두 보기") {}
                    .buttonStyle(.link)
            }

            if let stats = appState.todayStats {
                ForEach(stats.appUsage) { app in
                    DetailedAppRow(app: app, totalTime: stats.totalActiveTime)
                }
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }
}

/// 상세 앱 행
struct DetailedAppRow: View {
    let app: AppUsageSummary
    let totalTime: TimeInterval

    var body: some View {
        HStack(spacing: 12) {
            // 앱 아이콘
            Image(systemName: app.category.icon)
                .font(.title2)
                .frame(width: 32, height: 32)
                .foregroundColor(Color(app.category.color))

            VStack(alignment: .leading, spacing: 2) {
                Text(app.appName)
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text(app.category.rawValue)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // 사용 시간 및 비율
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatTime(app.totalTime))
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text(String(format: "%.1f%%", app.percentage))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // 프로그레스 바
            ProgressView(value: app.percentage, total: 100)
                .frame(width: 60)
        }
        .padding(.vertical, 4)
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

// MARK: - Placeholder Views

struct WeeklyView: View {
    var body: some View {
        Text("주간 통계 뷰")
            .navigationTitle("주간 통계")
    }
}

struct AppsView: View {
    var body: some View {
        Text("앱 관리 뷰")
            .navigationTitle("앱")
    }
}

struct CategoriesView: View {
    var body: some View {
        Text("카테고리 관리 뷰")
            .navigationTitle("카테고리")
    }
}

struct GoalsView: View {
    var body: some View {
        Text("목표 설정 뷰")
            .navigationTitle("목표")
    }
}

// MARK: - 설정 뷰

struct SettingsView: View {
    @AppStorage("isTrackingEnabled") private var isTrackingEnabled = true
    @AppStorage("launchAtLogin") private var launchAtLogin = false
    @AppStorage("idleThreshold") private var idleThreshold = 300.0
    @AppStorage("trackWindowTitles") private var trackWindowTitles = true

    var body: some View {
        TabView {
            // 일반 설정
            Form {
                Section("추적 설정") {
                    Toggle("활동 추적 활성화", isOn: $isTrackingEnabled)
                    Toggle("윈도우 제목 추적", isOn: $trackWindowTitles)

                    Picker("유휴 감지 시간", selection: $idleThreshold) {
                        Text("1분").tag(60.0)
                        Text("2분").tag(120.0)
                        Text("5분").tag(300.0)
                        Text("10분").tag(600.0)
                        Text("15분").tag(900.0)
                    }
                }

                Section("시스템") {
                    Toggle("로그인 시 자동 시작", isOn: $launchAtLogin)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("일반", systemImage: "gear")
            }

            // 알림 설정
            NotificationSettingsView()
                .tabItem {
                    Label("알림", systemImage: "bell")
                }

            // 데이터 관리
            DataManagementView()
                .tabItem {
                    Label("데이터", systemImage: "externaldrive")
                }

            // 권한 설정
            PermissionsView()
                .tabItem {
                    Label("권한", systemImage: "lock.shield")
                }
        }
        .frame(width: 500, height: 400)
    }
}

struct NotificationSettingsView: View {
    @AppStorage("goalReachedEnabled") private var goalReachedEnabled = true
    @AppStorage("hourlyReminderEnabled") private var hourlyReminderEnabled = false
    @AppStorage("dailySummaryEnabled") private var dailySummaryEnabled = true

    var body: some View {
        Form {
            Section("알림 유형") {
                Toggle("목표 달성 알림", isOn: $goalReachedEnabled)
                Toggle("시간당 리마인더", isOn: $hourlyReminderEnabled)
                Toggle("일일 요약 알림", isOn: $dailySummaryEnabled)
            }
        }
        .formStyle(.grouped)
    }
}

struct DataManagementView: View {
    @State private var dataRetentionDays = 90
    @State private var isExporting = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        Form {
            Section("데이터 보관") {
                Picker("데이터 보관 기간", selection: $dataRetentionDays) {
                    Text("30일").tag(30)
                    Text("60일").tag(60)
                    Text("90일").tag(90)
                    Text("180일").tag(180)
                    Text("1년").tag(365)
                    Text("무제한").tag(-1)
                }
            }

            Section("데이터 내보내기") {
                HStack {
                    Button("CSV로 내보내기") {
                        isExporting = true
                    }

                    Button("JSON으로 내보내기") {
                        isExporting = true
                    }
                }
            }

            Section("데이터 삭제") {
                Button("모든 데이터 삭제", role: .destructive) {
                    showDeleteConfirmation = true
                }
            }
        }
        .formStyle(.grouped)
        .alert("데이터 삭제", isPresented: $showDeleteConfirmation) {
            Button("취소", role: .cancel) {}
            Button("삭제", role: .destructive) {}
        } message: {
            Text("모든 활동 기록이 영구적으로 삭제됩니다. 이 작업은 되돌릴 수 없습니다.")
        }
    }
}

struct PermissionsView: View {
    @State private var hasAccessibilityPermission = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: hasAccessibilityPermission ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(hasAccessibilityPermission ? .green : .red)
                        Text("손쉬운 사용 권한")
                            .font(.headline)
                    }

                    Text("윈도우 제목을 추적하려면 손쉬운 사용 권한이 필요합니다.")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if !hasAccessibilityPermission {
                        Button("시스템 환경설정 열기") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            checkPermissions()
        }
    }

    private func checkPermissions() {
        // AXIsProcessTrusted()를 사용하여 권한 확인
        hasAccessibilityPermission = AXIsProcessTrusted()
    }
}

// MARK: - Placeholder Repository

final class SwiftDataActivityRepository: ActivityRepositoryProtocol {
    func saveActivityRecord(_ record: ActivityRecord) async throws {
        // SwiftData 구현
    }

    func fetchActivityRecords(from: Date, to: Date) async throws -> [ActivityRecord] {
        // SwiftData 구현
        return []
    }

    func getOrCreateApp(bundleId: String, name: String) async throws -> TrackedApp {
        // SwiftData 구현
        return TrackedApp(bundleIdentifier: bundleId, name: name)
    }

    func getOrCreateDailySummary(for date: Date) async throws -> DailySummary {
        // SwiftData 구현
        return DailySummary(date: date)
    }

    func fetchAllTrackedApps() async throws -> [TrackedApp] {
        // SwiftData 구현
        return []
    }
}
