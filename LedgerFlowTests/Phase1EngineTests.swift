import Foundation
import Testing

struct Phase1EngineTests {
    @Test func calculatorPrecedenceTest() throws {
        #expect(try ExpressionEvaluator.evaluate("100+50*2") == Decimal(200))
        #expect(try ExpressionEvaluator.evaluate("(100+50)*2") == Decimal(300))
        #expect(try ExpressionEvaluator.evaluate("1,000/4+50") == Decimal(300))
    }

    @Test func netWorthMultiCurrencyAndArchiveTest() {
        let catId = UUID()
        let cash = Account(group: .liquid, categoryId: catId, name: "台幣現金", currency: "TWD")
        let usdStock = Account(group: .liquid, categoryId: catId, name: "美股", currency: "USD")
        let cardDebt = Account(group: .liability, categoryId: catId, name: "信用卡", currency: "TWD")
        let archivedExcluded = Account(
            group: .nonLiquid, categoryId: catId, name: "舊車", currency: "TWD",
            isArchived: true, countInTotals: false
        )

        let txs = [
            Transaction(accountId: cash.id, kind: .startingValue, amount: 50_000, currency: "TWD"),
            Transaction(accountId: usdStock.id, kind: .startingValue, amount: 1_000, currency: "USD"),
            Transaction(accountId: cardDebt.id, kind: .startingValue, amount: 12_000, currency: "TWD"),
            Transaction(accountId: archivedExcluded.id, kind: .startingValue, amount: 300_000, currency: "TWD")
        ]

        let summary = FinanceEngine.netWorthSummary(
            accounts: [cash, usdStock, cardDebt, archivedExcluded],
            transactions: txs,
            primaryCurrency: "TWD",
            exchangeRatesToPrimary: ["USD": Decimal(32)]
        )

        #expect(summary.liquidAssets == Decimal(82_000))
        #expect(summary.liabilities == Decimal(12_000))
        #expect(summary.netWorth == Decimal(70_000))
    }

    @Test func budgetSpecExampleAndExclusionsTest() throws {
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 21))!
        let end = cal.date(from: DateComponents(year: 2026, month: 12, day: 31))!

        let catId = UUID()
        let activeAcc = Account(group: .liquid, categoryId: catId, name: "日常帳戶", currency: "TWD")
        let archivedAcc = Account(
            group: .liquid, categoryId: catId, name: "封存帳戶", currency: "TWD",
            isArchived: true, countInTotals: true
        )
        let budget = Budget(name: "本月支出", limitAmount: 10_000, currency: "TWD")

        let pair = try TransferService.makeTransferPair(
            from: activeAcc, to: archivedAcc, sourceAmount: 5_000, destinationAmount: 5_000,
            sourceToPrimaryRate: 1, destinationToPrimaryRate: 1, dateTime: today
        )

        let txs = [
            Transaction(accountId: activeAcc.id, kind: .decrease, amount: 6_000, currency: "TWD", dateTime: today),
            Transaction(accountId: activeAcc.id, kind: .decrease, amount: 2_000, currency: "TWD", dateTime: today, countInBudget: false),
            Transaction(accountId: archivedAcc.id, kind: .decrease, amount: 3_000, currency: "TWD", dateTime: today),
            pair.outgoing, pair.incoming
        ]

        let status = BudgetEngine.evaluate(
            budget: budget,
            transactions: txs,
            accountsById: [activeAcc.id: activeAcc, archivedAcc.id: archivedAcc],
            exchangeRatesToBudgetCurrency: [:],
            periodStart: start,
            periodEnd: end,
            today: today
        )

        #expect(status.used == Decimal(6_000))
        #expect(status.remaining == Decimal(4_000))
        #expect(status.dailyAvailable == Decimal(400))
        #expect(status.dailyAverage == Decimal(300))
        #expect(status.projectedOverspend == false)
        #expect(status.triggeredThresholds.contains(.remaining50))
    }

    @Test func amountPrefixSearchTest() {
        #expect(TransferService.matchesAmountQuery(Decimal(269), query: "269"))
        #expect(TransferService.matchesAmountQuery(Decimal(2690), query: "269"))
        #expect(TransferService.matchesAmountQuery(Decimal(26900), query: "269"))
        #expect(!TransferService.matchesAmountQuery(Decimal(1269), query: "269"))
    }
}
