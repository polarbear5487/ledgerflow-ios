import SwiftUI
import SwiftData

struct TransactionEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var allCategories: [Category]
    @Query private var merchants: [Merchant]
    @Query private var allTransactions: [Transaction]

    var preselectedAccount: Account? = nil
    var editingTransaction: Transaction? = nil

    @State private var direction: TransactionKind = .decrease
    @State private var selectedAccountId: UUID?
    @State private var currency: String = "TWD"
    @State private var amountExpression: String = ""
    @State private var isPercentMode: Bool = false
    @State private var unitPriceText: String = ""
    @State private var selectedCategoryId: UUID?
    @State private var dateTime: Date = .now
    @State private var merchantName: String = ""
    @State private var note: String = ""
    @State private var countInBudget: Bool = true

    @State private var showDeleteConfirm = false
    @State private var showTransferDeleteDialog = false
    @State private var errorMessage: String?

    private var txCategories: [Category] {
        allCategories.filter { $0.scope == .transaction }
    }

    private var selectedAccount: Account? {
        accounts.first { $0.id == selectedAccountId }
    }

    private var selectableAccounts: [Account] {
        accounts.filter { !$0.isArchived || $0.id == selectedAccountId }
    }

    private var isStartingValueEdit: Bool {
        editingTransaction?.kind == .startingValue
    }

    private var canSave: Bool {
        selectedAccount != nil && !amountExpression.isEmpty
    }

    private var isErrorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private var formattedExpressionDisplay: String {
        if amountExpression.isEmpty { return "0" }
        return isPercentMode ? "\(amountExpression)%" : amountExpression
    }

    var body: some View {
        NavigationStack {
            Form {
                directionSection
                accountAndAmountSection
                categorySection
                detailsSection
                extrasSection
                deleteSection
            }
            .navigationTitle(editingTransaction == nil ? "新增交易" : "編輯交易")
            .onAppear { loadInitialState() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { saveTransaction() }
                        .disabled(!canSave)
                }
            }
            .alert("無法儲存", isPresented: isErrorPresented) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .alert("確定要永久刪除此筆交易？", isPresented: $showDeleteConfirm) {
                Button("取消", role: .cancel) {}
                Button("刪除", role: .destructive) { deleteTransaction(includePair: false) }
            }
            .confirmationDialog("此筆為配對轉帳", isPresented: $showTransferDeleteDialog, titleVisibility: .visible) {
                Button("連同另一邊轉帳一併刪除", role: .destructive) { deleteTransaction(includePair: true) }
                Button("僅刪除此筆", role: .destructive) { deleteTransaction(includePair: false) }
                Button("取消", role: .cancel) {}
            } message: {
                Text("是否要同時刪除對應帳戶的配對轉帳紀錄？")
            }
        }
    }

    @ViewBuilder
    private var directionSection: some View {
        if editingTransaction?.kind != .transfer && !isStartingValueEdit {
            let isLiability = selectedAccount?.group == .liability
            Section {
                Picker("方向", selection: $direction) {
                    Text(isLiability ? "還款" : "支出").tag(TransactionKind.decrease)
                    Text(isLiability ? "新增債務" : "收入").tag(TransactionKind.increase)
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var accountAndAmountSection: some View {
        Section("帳戶與金額") {
            Picker("帳戶", selection: $selectedAccountId) {
                ForEach(selectableAccounts, id: \.id) { acc in
                    Text(acc.name).tag(Optional(acc.id))
                }
            }
            .disabled(isStartingValueEdit)

            HStack {
                Picker("幣別", selection: $currency) {
                    ForEach(AppSettings.supportedCurrencies, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
                .labelsHidden()
                Spacer()
                Text(formattedExpressionDisplay)
                    .font(.title2.bold().monospacedDigit())
            }

            if selectedAccount?.isTickerAccount == true {
                TextField("成交單價（自動反推買賣數量）", text: $unitPriceText)
            }

            CalculatorKeypadView(
                expression: $amountExpression,
                isPercentMode: $isPercentMode,
                allowPercentMode: settings.isProUnlocked
            )
        }
    }

    private var categorySection: some View {
        Section("分類") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(txCategories, id: \.id) { cat in
                        categoryChip(cat)
                    }
                }
            }
        }
    }

    private func categoryChip(_ cat: Category) -> some View {
        let isSelected = (selectedCategoryId == cat.id)
        let bgColor: Color = isSelected ? Color.accentColor : Color.secondary.opacity(0.15)
        let fgColor: Color = isSelected ? Color.white : Color.primary

        return Button(cat.name) {
            selectedCategoryId = isSelected ? nil : cat.id
        }
        .font(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(bgColor, in: Capsule())
        .foregroundStyle(fgColor)
        .buttonStyle(.plain)
    }

    private var detailsSection: some View {
        Section("日期、商家與備註") {
            HStack {
                Button { shiftDate(by: -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.borderless)
                DatePicker("時間", selection: $dateTime)
                Button { shiftDate(by: 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.borderless)
            }
            TextField("商家（輸入既有商家自動帶入分類）", text: $merchantName)
                .onChange(of: merchantName) { _, newValue in
                    applyLearnedCategory(for: newValue)
                }
            TextField("備註", text: $note)
        }
    }

    private var extrasSection: some View {
        Section("附加選項") {
            Toggle("計入預算 (Count in Budget)", isOn: $countInBudget)
                .disabled(editingTransaction?.kind == .transfer)
            HStack(spacing: 16) {
                Label("收據 OCR（Phase 3）", systemImage: "paperclip").foregroundStyle(Color.secondary)
                Spacer()
                Label("地點（Phase 3）", systemImage: "mappin.and.ellipse").foregroundStyle(Color.secondary)
            }
            .font(.caption)
        }
    }

    @ViewBuilder
    private var deleteSection: some View {
        if editingTransaction != nil {
            Section {
                Button("刪除此交易", role: .destructive) {
                    if let tx = editingTransaction,
                       TransferService.pairedTransaction(for: tx, in: allTransactions) != nil {
                        showTransferDeleteDialog = true
                    } else {
                        showDeleteConfirm = true
                    }
                }
            }
        }
    }

    private func loadInitialState() {
        if let tx = editingTransaction {
            direction = (tx.kind == .increase || tx.kind == .decrease) ? tx.kind : .decrease
            selectedAccountId = tx.accountId
            currency = tx.currency
            amountExpression = NSDecimalNumber(decimal: abs(tx.amount)).stringValue
            isPercentMode = tx.percentChange != nil
            if let p = tx.unitPrice { unitPriceText = NSDecimalNumber(decimal: p).stringValue }
            selectedCategoryId = tx.categoryId
            dateTime = tx.dateTime
            note = tx.note
            countInBudget = tx.countInBudget
            if let mId = tx.merchantId, let m = merchants.first(where: { $0.id == mId }) {
                merchantName = m.name
            }
        } else {
            let defaultAcc = preselectedAccount ?? accounts.first(where: { !$0.isArchived })
            selectedAccountId = defaultAcc?.id
            currency = defaultAcc?.currency ?? settings.primaryCurrency
        }
    }

    private func shiftDate(by days: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: days, to: dateTime) {
            dateTime = next
        }
    }

    private func applyLearnedCategory(for name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let match = merchants.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }),
           let learnedCat = match.defaultCategoryId {
            selectedCategoryId = learnedCat
        }
    }

    private func upsertMerchant(name: String, categoryId: UUID?) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let existing = merchants.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            if let cat = categoryId { existing.defaultCategoryId = cat }
            existing.updatedAt = .now
            return existing.id
        } else {
            let created = Merchant(name: trimmed, defaultCategoryId: categoryId)
            context.insert(created)
            return created.id
        }
    }

    private func saveTransaction() {
        guard let acc = selectedAccount else { return }
        guard let rawVal = try? ExpressionEvaluator.evaluate(amountExpression), rawVal > 0 else {
            errorMessage = "請輸入大於 0 的有效算式或金額。"
            return
        }

        let finalAmount: Decimal
        let percentVal: Decimal?
        if isPercentMode {
            let bal = FinanceEngine.accountBalance(for: acc, transactions: allTransactions)
            finalAmount = abs(FinanceEngine.amountFromPercentChange(currentBalance: bal, percentChange: rawVal))
            percentVal = rawVal
        } else {
            finalAmount = rawVal
            percentVal = nil
        }

        let toAccountRate = settings.rate(from: currency, to: acc.currency)
        let toPrimaryRate = settings.rate(from: currency, to: settings.primaryCurrency)
        let accAmount = finalAmount * toAccountRate
        let primaryAmount = finalAmount * toPrimaryRate

        let unitPrice = Decimal(string: unitPriceText)
        let derivedQty: Decimal? = (acc.isTickerAccount && (unitPrice ?? 0) > 0) ? (accAmount / unitPrice!) : nil
        let merchantId = upsertMerchant(name: merchantName, categoryId: selectedCategoryId)

        if let tx = editingTransaction {
            if tx.accountId != acc.id {
                do { try TransferService.validateMove(tx) } catch {
                    errorMessage = "起始值交易不可移動到其他帳戶。"
                    return
                }
                tx.accountId = acc.id
            }
            if tx.kind == .increase || tx.kind == .decrease { tx.kind = direction }
            tx.amount = finalAmount
            tx.currency = currency
            tx.accountAmount = accAmount
            tx.primaryAmount = primaryAmount
            tx.exchangeRateSnapshot = toPrimaryRate
            tx.percentChange = percentVal
            tx.categoryId = selectedCategoryId
            tx.merchantId = merchantId
            tx.note = note
            tx.dateTime = dateTime
            tx.countInBudget = (tx.kind == .transfer) ? false : countInBudget
            tx.unitPrice = unitPrice
            tx.quantity = derivedQty
            tx.updatedAt = .now
        } else {
            let tx = Transaction(
                accountId: acc.id,
                kind: direction,
                amount: finalAmount,
                currency: currency,
                accountAmount: accAmount,
                primaryAmount: primaryAmount,
                exchangeRateSnapshot: toPrimaryRate,
                percentChange: percentVal,
                categoryId: selectedCategoryId,
                merchantId: merchantId,
                note: note,
                dateTime: dateTime,
                countInBudget: countInBudget,
                unitPrice: unitPrice,
                quantity: derivedQty
            )
            context.insert(tx)
        }
        dismiss()
    }

    private func deleteTransaction(includePair: Bool) {
        guard let tx = editingTransaction else { return }
        if includePair, let pair = TransferService.pairedTransaction(for: tx, in: allTransactions) {
            context.delete(pair)
        }
        context.delete(tx)
        dismiss()
    }
}
