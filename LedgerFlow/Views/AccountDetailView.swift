import SwiftUI
import SwiftData

struct AccountDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    @Bindable var account: Account
    let isAmountMasked: Bool

    @Query(sort: \Transaction.dateTime, order: .reverse) private var allTransactions: [Transaction]

    @State private var showAddTx = false
    @State private var showTransfer = false
    @State private var showUpdateValue = false
    @State private var newValuationText = ""
    @State private var showArchiveDialog = false
    @State private var showDeleteStep1 = false
    @State private var showDeleteStep2 = false
    @State private var editingTransaction: Transaction?

    private var accountTransactions: [Transaction] {
        allTransactions.filter { $0.accountId == account.id }
    }

    private var currentBalance: Decimal {
        FinanceEngine.accountBalance(for: account, transactions: allTransactions)
    }

    var body: some View {
        List {
            balanceSection
            tickerSection
            transactionsSection
        }
        .navigationTitle(account.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                actionMenu
            }
        }
        .sheet(isPresented: $showAddTx) {
            TransactionEditorView(preselectedAccount: account)
        }
        .sheet(item: $editingTransaction) { tx in
            TransactionEditorView(editingTransaction: tx)
        }
        .sheet(isPresented: $showTransfer) {
            TransferView(sourceAccount: account)
        }
        .alert("更新今日估值", isPresented: $showUpdateValue) {
            TextField("新估值（\(account.currency)）", text: $newValuationText)
            Button("取消", role: .cancel) {}
            Button("儲存差額") { applyValuationAdjustment() }
        } message: {
            Text("系統會將差額自動記為一筆 adjustment 交易，保留完整歷史。")
        }
        .confirmationDialog("封存帳戶", isPresented: $showArchiveDialog, titleVisibility: .visible) {
            Button("封存並移出總額") {
                account.isArchived = true
                account.countInTotals = false
            }
            Button("封存但仍計入總額") {
                account.isArchived = true
                account.countInTotals = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("封存帳戶的交易不會計入預算，日後可隨時還原。")
        }
        .alert("確定要刪除「\(account.name)」？", isPresented: $showDeleteStep1) {
            Button("取消", role: .cancel) {}
            Button("繼續刪除", role: .destructive) { showDeleteStep2 = true }
        } message: {
            Text("此帳戶共有 \(accountTransactions.count) 筆交易，刪除後無法復原。")
        }
        .alert("最後確認：永久刪除", isPresented: $showDeleteStep2) {
            Button("取消", role: .cancel) {}
            Button("確認永久刪除", role: .destructive) { deleteAccountAndTransactions() }
        } message: {
            Text("若僅想隱藏帳戶，建議改用「封存」。")
        }
    }

    private var balanceSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(account.isArchived ? "已封存帳戶" : "目前餘額")
                    .font(.caption).foregroundStyle(Color.secondary)
                Text(MoneyFormat.string(currentBalance, currency: account.currency, masked: isAmountMasked))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .padding(.vertical, 4)

            if account.isArchived {
                Toggle("仍計入總額與圖表", isOn: $account.countInTotals)
            }
        }
    }

    @ViewBuilder
    private var tickerSection: some View {
        if let perf = FinanceEngine.tickerPerformance(for: account, transactions: allTransactions) {
            Section("市場行情卡片（\(account.tickerSymbol?.uppercased() ?? "")）") {
                LabeledContent("持有數量", value: NSDecimalNumber(decimal: perf.totalQuantity).stringValue)
                LabeledContent("平均買入價", value: MoneyFormat.string(perf.averageBuyPrice, currency: account.currency, masked: isAmountMasked))
                LabeledContent("未實現損益", value: MoneyFormat.string(perf.unrealizedPnL, currency: account.currency, masked: isAmountMasked))
                if perf.isStaleOrOffline {
                    Text("離線或超過 5 分鐘未刷新，顯示最後已知市價")
                        .font(.caption).foregroundStyle(Color.orange)
                }
            }
        }
    }

    private var transactionsSection: some View {
        Section("交易紀錄") {
            if accountTransactions.isEmpty {
                Text("尚無交易紀錄").foregroundStyle(Color.secondary)
            } else {
                ForEach(accountTransactions, id: \.id) { tx in
                    Button {
                        editingTransaction = tx
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(txTitle(tx)).foregroundStyle(Color.primary)
                                Text(tx.dateTime.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(Color.secondary)
                            }
                            Spacer()
                            Text(signedAmountText(tx))
                                .monospacedDigit()
                                .foregroundStyle(amountColor(tx))
                        }
                    }
                }
            }
        }
    }

    private var actionMenu: some View {
        Menu {
            Button {
                showAddTx = true
            } label: {
                Label(account.group == .liability ? "新增還款" : "新增交易", systemImage: "plus")
            }
            Button {
                newValuationText = NSDecimalNumber(decimal: currentBalance).stringValue
                showUpdateValue = true
            } label: {
                Label("更新估值 (Update Value)", systemImage: "slider.horizontal.3")
            }
            Button {
                showTransfer = true
            } label: {
                Label("轉帳 (Transfer)", systemImage: "arrow.left.arrow.right")
            }
            Divider()
            if account.isArchived {
                Button("取消封存 (Unarchive)") {
                    account.isArchived = false
                    account.countInTotals = true
                    account.updatedAt = .now
                }
            } else {
                Button("封存帳戶 (Archive)") { showArchiveDialog = true }
            }
            Button("永久刪除帳戶", role: .destructive) { showDeleteStep1 = true }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    private func applyValuationAdjustment() {
        guard let newVal = try? ExpressionEvaluator.evaluate(newValuationText) else { return }
        let delta = FinanceEngine.adjustmentDelta(currentBalance: currentBalance, newValuation: newVal)
        guard delta != 0 else { return }
        let rate = settings.rate(from: account.currency, to: settings.primaryCurrency)
        let adj = Transaction(
            accountId: account.id,
            kind: .adjustment,
            amount: delta,
            currency: account.currency,
            accountAmount: delta,
            primaryAmount: delta * rate,
            exchangeRateSnapshot: rate,
            note: "估值調整",
            countInBudget: false
        )
        context.insert(adj)
    }

    private func deleteAccountAndTransactions() {
        for tx in accountTransactions { context.delete(tx) }
        context.delete(account)
        dismiss()
    }

    private func txTitle(_ tx: Transaction) -> String {
        if !tx.note.isEmpty { return tx.note }
        switch tx.kind {
        case .startingValue: return "起始餘額"
        case .adjustment: return "估值調整"
        case .transfer: return tx.transferRole == .outgoing ? "轉出" : "轉入"
        case .increase: return account.group == .liability ? "新增債務" : "收入"
        case .decrease: return account.group == .liability ? "還款" : "支出"
        }
    }

    private func signedAmountText(_ tx: Transaction) -> String {
        let formatted = MoneyFormat.string(abs(tx.accountAmount), currency: account.currency, masked: isAmountMasked)
        if isAmountMasked { return formatted }
        switch tx.kind {
        case .decrease: return "-\(formatted)"
        case .transfer: return tx.transferRole == .outgoing ? "-\(formatted)" : "+\(formatted)"
        case .adjustment: return tx.accountAmount >= 0 ? "+\(formatted)" : "-\(formatted)"
        default: return "+\(formatted)"
        }
    }

    private func amountColor(_ tx: Transaction) -> Color {
        switch tx.kind {
        case .decrease: return Color.red
        case .transfer: return Color.secondary
        case .adjustment: return tx.accountAmount >= 0 ? Color.green : Color.red
        default: return Color.green
        }
    }
}
