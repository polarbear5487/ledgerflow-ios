import SwiftUI
import SwiftData

@main
struct LedgerFlowApp: App {
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootNavigationView()
                .environment(settings)
        }
        .modelContainer(for: [
            Account.self,
            Transaction.self,
            Category.self,
            Merchant.self,
            Place.self,
            Receipt.self,
            Budget.self,
            Goal.self,
            RecurringTransaction.self
        ])
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case home = "首頁"
    case insights = "洞察"
    case transactions = "交易"
    case plan = "計畫"
    case settings = "設定"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .insights: return "chart.bar.xaxis"
        case .transactions: return "list.bullet.rectangle"
        case .plan: return "target"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootNavigationView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedTab: AppTab = .home
    @State private var showAddTransaction = false
    @State private var showSettingsSheet = false

    private var usesSidebar: Bool {
        #if os(macOS)
        return true
        #else
        return horizontalSizeClass == .regular
        #endif
    }

    private var sidebarSelection: Binding<AppTab?> {
        Binding(
            get: { selectedTab },
            set: { if let v = $0 { selectedTab = v } }
        )
    }

    var body: some View {
        Group {
            if usesSidebar {
                NavigationSplitView {
                    List(AppTab.allCases, selection: sidebarSelection) { tab in
                        Label(tab.rawValue, systemImage: tab.icon).tag(tab)
                    }
                    .navigationTitle("LedgerFlow")
                    .toolbar {
                        ToolbarItem {
                            Button { showAddTransaction = true } label: {
                                Label("新增交易", systemImage: "plus.circle.fill")
                            }
                            .keyboardShortcut("n", modifiers: .command)
                        }
                    }
                } detail: {
                    tabContent(selectedTab)
                }
            } else {
                VStack(spacing: 0) {
                    tabContent(selectedTab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    compactBottomBar
                }
            }
        }
        .onAppear {
            SeedDataService.seedDefaultCategoriesIfNeeded(context: context)
        }
        .sheet(isPresented: $showAddTransaction) {
            TransactionEditorView()
        }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsPlaceholderView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showSettingsSheet = false }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView(onOpenSettings: { showSettingsSheet = true })
        case .insights:
            Phase2PlaceholderView(title: "洞察 Insights", subtitle: "Phase 2：本期 vs 上期比較與分類／帳戶／商家下鑽")
        case .transactions:
            Phase2PlaceholderView(title: "交易列表 Transactions", subtitle: "Phase 2：期間圖表、多條件篩選與金額前綴搜尋")
        case .plan:
            Phase2PlaceholderView(title: "計畫 Plan", subtitle: "Phase 2：預算、儲蓄目標與定期交易管理")
        case .settings:
            SettingsPlaceholderView()
        }
    }

    private var compactBottomBar: some View {
        HStack {
            tabButton(.home)
            tabButton(.insights)
            Button {
                showAddTransaction = true
            } label: {
                Image(systemName: "plus")
                    .font(.title2.bold())
                    .foregroundStyle(Color.white)
                    .frame(width: 50, height: 50)
                    .background(Color.accentColor, in: Circle())
                    .shadow(radius: 3)
            }
            .accessibilityLabel("新增交易")
            .padding(.horizontal, 6)
            tabButton(.transactions)
            tabButton(.plan)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let fgColor: Color = (selectedTab == tab) ? Color.accentColor : Color.secondary
        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon).font(.system(size: 18))
                Text(tab.rawValue).font(.caption2)
            }
            .foregroundStyle(fgColor)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

struct Phase2PlaceholderView: View {
    let title: String
    let subtitle: String
    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: "hammer.fill", description: Text(subtitle))
                .navigationTitle(title)
        }
    }
}

struct SettingsPlaceholderView: View {
    @Environment(AppSettings.self) private var settings
    var body: some View {
        @Bindable var bindable = settings
        Form {
            Section("偏好設定（Phase 1 預覽）") {
                Picker("主幣別", selection: $bindable.primaryCurrency) {
                    ForEach(AppSettings.supportedCurrencies, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
                Picker("期間模式", selection: $bindable.periodMode) {
                    Text("依日曆 (Calendar)").tag(PeriodMode.calendar)
                    Text("往回推算 (Last)").tag(PeriodMode.last)
                }
                Toggle("自用解鎖全部上限", isOn: $bindable.isProUnlocked)
            }
        }
        .navigationTitle("設定")
    }
}
