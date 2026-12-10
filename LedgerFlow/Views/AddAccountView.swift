import SwiftUI
import SwiftData

struct AddAccountView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    @Query(sort: \Category.sortOrder) private var allCategories: [Category]

    @State private var group: AccountGroup = .liquid
    @State private var selectedCategoryId: UUID?
    @State private var name = ""
    @State private var icon = "banknote"
    @State private var iconColor = "#0A84FF"
    @State private var currency = "TWD"
    @State private var tickerSymbol = ""
    @State private var purchasePriceText = ""
    @State private var amountExpression = "0"
    @State private var isPercentDummy = false
    @State private var balanceDate = Date.now

    private let iconOptions = ["banknote", "creditcard", "building.columns", "chart.line.uptrend.xyaxis", "bitcoinsign.circle", "house.fill", "car.fill"]
    private let colorOptions = ["#0A84FF", "#34C759", "#FF9500", "#AF52DE", "#FF3B30", "#5AC8FA"]

    private var accountCategories: [Category] {
        allCategories.filter { $0.scope == .account }
    }

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                typeAndCategorySection
                nameAndStyleSection
                tickerSection
                startingBalanceSection
            }
            .navigationTitle("新增帳戶")
            .onAppear {
                currency = settings.primaryCurrency
                selectedCategoryId = accountCategories.first?.id
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("建立") { saveAccount() }
                        .disabled(!canCreate)
                }
            }
        }
    }

    private var typeAndCategorySection: some View {
        Section("1. 帳戶類型與分類") {
            Picker("類型", selection: $group) {
                Text("流動資產").tag(AccountGroup.liquid)
                Text("非流動資產").tag(AccountGroup.nonLiquid)
                Text("負債").tag(AccountGroup.liability)
            }
            .pickerStyle(.segmented)

            Picker("分類", selection: $selectedCategoryId) {
                ForEach(accountCategories, id: \.id) { cat in
                    Text(cat.name).tag(Optional(cat.id))
                }
            }
        }
    }

    private var nameAndStyleSection: some View {
        Section("2. 名稱與樣式") {
            TextField("帳戶名稱（如：富邦活存、台積電）", text: $name)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(iconOptions, id: \.self) { sym in
                        iconItem(sym)
                    }
                }
            }
            HStack(spacing: 12) {
                ForEach(colorOptions, id: \.self) { hex in
                    colorDot(hex)
                }
            }
        }
    }

    private func iconItem(_ sym: String) -> some View {
        let isSelected = (icon == sym)
        let bgColor: Color = isSelected ? Color(hex: iconColor) : Color.secondary.opacity(0.15)
        let fgColor: Color = isSelected ? Color.white : Color.primary

        return Image(systemName: sym)
            .frame(width: 36, height: 36)
            .background(bgColor, in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(fgColor)
            .onTapGesture { icon = sym }
    }

    private func colorDot(_ hex: String) -> some View {
        let lineWidth: CGFloat = (iconColor == hex) ? 2 : 0

        return Circle()
            .fill(Color(hex: hex))
            .frame(width: 26, height: 26)
            .overlay(Circle().stroke(Color.primary, lineWidth: lineWidth))
            .onTapGesture { iconColor = hex }
    }

    private var tickerSection: some View {
        Section("3. 市場行情（選填：股票 / ETF / 加密貨幣）") {
            TextField("Ticker 代號（如：2330.TW、BTC-USD）", text: $tickerSymbol)
            if !tickerSymbol.trimmingCharacters(in: .whitespaces).isEmpty {
                TextField("買入均價（用於反推持有數量與損益）", text: $purchasePriceText)
            }
        }
    }

    private var startingBalanceSection: some View {
        Section("4. 起始餘額與基準日期") {
            Picker("幣別", selection: $currency) {
                ForEach(AppSettings.supportedCurrencies, id: \.self) { code in
                    Text(code).tag(code)
                }
            }
            DatePicker("基準日期", selection: $balanceDate, displayedComponents: [.date])

            HStack {
                Text("起始金額")
                Spacer()
                Text(amountExpression.isEmpty ? "0" : amountExpression)
                    .font(.title3.bold().monospacedDigit())
            }
            CalculatorKeypadView(expression: $amountExpression, isPercentMode: $isPercentDummy)
        }
    }

    private func saveAccount() {
        let startingAmount = (try? ExpressionEvaluator.evaluate(amountExpression)) ?? 0
        let trimmedTicker = tickerSymbol.trimmingCharacters(in: .whitespacesAndNewlines)
        let buyPrice = Decimal(string: purchasePriceText)
        let derivedQty: Decimal? = (!trimmedTicker.isEmpty && (buyPrice ?? 0) > 0)
            ? (startingAmount / buyPrice!)
            : nil

        let account = Account(
            group: group,
            categoryId: selectedCategoryId ?? UUID(),
            name: name.trimmingCharacters(in: .whitespaces),
            icon: icon,
            iconColor: iconColor,
            currency: currency,
            tickerSymbol: trimmedTicker.isEmpty ? nil : trimmedTicker.uppercased(),
            purchasePrice: buyPrice,
            quantity: derivedQty,
            latestMarketPrice: buyPrice,
            balanceDate: balanceDate
        )
        context.insert(account)

        let rate = settings.rate(from: currency, to: settings.primaryCurrency)
        let startTx = Transaction(
            accountId: account.id,
            kind: .startingValue,
            amount: startingAmount,
            currency: currency,
            accountAmount: startingAmount,
            primaryAmount: startingAmount * rate,
            exchangeRateSnapshot: rate,
            note: "起始餘額",
            dateTime: balanceDate,
            countInBudget: false,
            unitPrice: buyPrice,
            quantity: derivedQty
        )
        context.insert(startTx)
        dismiss()
    }
}
