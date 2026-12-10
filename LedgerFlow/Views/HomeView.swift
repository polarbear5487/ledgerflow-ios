import SwiftUI
import SwiftData

enum HomeDisplayMetric: String, CaseIterable {
    case netWorth = "淨資產"
    case assets = "總資產"
    case liabilities = "總負債"
}

struct HomeView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Transaction.dateTime, order: .reverse) private var transactions: [Transaction]

    var onOpenSettings: () -> Void

    @State private var metric: HomeDisplayMetric = .netWorth
    @State private var isAmountMasked = false
    @State private var showAddAccount = false

    private var summary: NetWorthSummary {
        FinanceEngine.netWorthSummary(
            accounts: accounts,
            transactions: transactions,
            primaryCurrency: settings.primaryCurrency,
            exchangeRatesToPrimary: settings.exchangeRatesToPrimary
        )
    }

    private var displayedAmount: Decimal {
        switch metric {
        case .netWorth: return summary.netWorth
        case .assets: return summary.totalAssets
        case .liabilities: return summary.liabilities
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if accounts.isEmpty {
                    ContentUnavailableView {
                        Label("建立你的第一個帳戶", systemImage: "wallet.pass")
                    } description: {
                        Text("加入現金、銀行卡片、投資標的或負債，立即掌握即時淨資產。")
                    } actions: {
                        Button("新增帳戶") { showAddAccount = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        headerCard
                        accountSection(title: "流動資產", items: activeAccounts(in: .liquid))
                        accountSection(title: "非流動資產", items: activeAccounts(in: .nonLiquid))
                        accountSection(title: "負債", items: activeAccounts(in: .liability))
                        archivedSection
                    }
                }
            }
            .navigationTitle("淨值總覽")
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAddAccount = true } label: {
                        Image(systemName: "plus")
                    }
                }
                #else
                ToolbarItem(placement: .primaryAction) {
                    Button { showAddAccount = true } label: {
                        Label("新增帳戶", systemImage: "plus")
                    }
                }
                #endif
            }
            .sheet(isPresented: $showAddAccount) {
                AddAccountView()
            }
        }
    }

    private var headerCard: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Picker("檢視項目", selection: $metric) {
                    ForEach(HomeDisplayMetric.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 4) {
                    Text(metric.rawValue)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                    Text(MoneyFormat.string(displayedAmount, currency: settings.primaryCurrency, masked: isAmountMasked))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                isAmountMasked.toggle()
                            }
                        }
                        .accessibilityLabel(isAmountMasked ? "金額已隱藏，點兩下顯示" : "目前\(metric.rawValue)")
                }
                .padding(.vertical, 4)

                HStack {
                    Text("資產 \(MoneyFormat.string(summary.totalAssets, currency: settings.primaryCurrency, masked: isAmountMasked))")
                    Spacer()
                    Text("負債 \(MoneyFormat.string(summary.liabilities, currency: settings.primaryCurrency, masked: isAmountMasked))")
                }
                .font(.caption)
                .foregroundStyle(Color.secondary)
            }
            .padding(.vertical, 6)
        }
    }

    private func activeAccounts(in group: AccountGroup) -> [Account] {
        accounts.filter { !$0.isArchived && $0.group == group }
    }

    @ViewBuilder
    private func accountSection(title: String, items: [Account]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items, id: \.id) { acc in
                    NavigationLink {
                        AccountDetailView(account: acc, isAmountMasked: isAmountMasked)
                    } label: {
                        accountRow(acc)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var archivedSection: some View {
        let archived = accounts.filter { $0.isArchived }
        if !archived.isEmpty {
            Section("已封存") {
                ForEach(archived, id: \.id) { acc in
                    NavigationLink {
                        AccountDetailView(account: acc, isAmountMasked: isAmountMasked)
                    } label: {
                        accountRow(acc)
                            .opacity(0.65)
                    }
                }
            }
        }
    }

    private func accountRow(_ acc: Account) -> some View {
        let bal = FinanceEngine.accountBalance(for: acc, transactions: transactions)
        return HStack(spacing: 12) {
            Image(systemName: acc.icon)
                .foregroundStyle(Color.white)
                .frame(width: 34, height: 34)
                .background(Color(hex: acc.iconColor), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(acc.name).font(.body.weight(.medium))
                if let ticker = acc.tickerSymbol, !ticker.isEmpty {
                    Text(ticker.uppercased()).font(.caption).foregroundStyle(Color.secondary)
                } else if acc.isArchived {
                    Text(acc.countInTotals ? "已封存（計入總額）" : "已封存（不計總額）")
                        .font(.caption).foregroundStyle(Color.secondary)
                }
            }
            Spacer()
            Text(MoneyFormat.string(bal, currency: acc.currency, masked: isAmountMasked))
                .font(.body.monospacedDigit())
        }
    }
}
