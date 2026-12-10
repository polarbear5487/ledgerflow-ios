import Foundation

// MARK: - 1. Decimal 計算機鍵盤解析器（支援先乘除後加減）

enum ExpressionError: Error, Equatable {
    case invalidExpression
    case divisionByZero
}

struct ExpressionEvaluator {
    private enum Token {
        case number(Decimal)
        case op(Character)
        case leftParen
        case rightParen
    }

    static func evaluate(_ raw: String) throws -> Decimal {
        let cleaned = raw
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: " ", with: "")

        guard !cleaned.isEmpty else { throw ExpressionError.invalidExpression }

        let tokens = try tokenize(cleaned)
        let rpn = try toRPN(tokens)
        return try evalRPN(rpn)
    }

    private static func tokenize(_ input: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(input)
        var i = 0

        while i < chars.count {
            let c = chars[i]
            let isUnaryMinus = (c == "-") && (tokens.isEmpty || isOperatorOrLeftParen(tokens.last!))

            if c.isNumber || c == "." || isUnaryMinus {
                var numStr = ""
                if isUnaryMinus {
                    numStr.append("-")
                    i += 1
                }
                var dotCount = 0
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") {
                    if chars[i] == "." { dotCount += 1 }
                    if dotCount > 1 { throw ExpressionError.invalidExpression }
                    numStr.append(chars[i])
                    i += 1
                }
                guard let dec = Decimal(string: numStr, locale: Locale(identifier: "en_US_POSIX")) else {
                    throw ExpressionError.invalidExpression
                }
                tokens.append(.number(dec))
            } else if "+-*/".contains(c) {
                tokens.append(.op(c))
                i += 1
            } else if c == "(" {
                tokens.append(.leftParen)
                i += 1
            } else if c == ")" {
                tokens.append(.rightParen)
                i += 1
            } else {
                throw ExpressionError.invalidExpression
            }
        }
        return tokens
    }

    private static func isOperatorOrLeftParen(_ token: Token) -> Bool {
        switch token {
        case .op, .leftParen: return true
        default: return false
        }
    }

    private static func precedence(_ op: Character) -> Int {
        (op == "*" || op == "/") ? 2 : 1
    }

    private static func toRPN(_ tokens: [Token]) throws -> [Token] {
        var output: [Token] = []
        var stack: [Token] = []

        for token in tokens {
            switch token {
            case .number:
                output.append(token)
            case .op(let o1):
                while let top = stack.last {
                    if case .op(let o2) = top, precedence(o2) >= precedence(o1) {
                        output.append(stack.removeLast())
                    } else {
                        break
                    }
                }
                stack.append(token)
            case .leftParen:
                stack.append(token)
            case .rightParen:
                var matched = false
                while let top = stack.popLast() {
                    if case .leftParen = top {
                        matched = true
                        break
                    }
                    output.append(top)
                }
                if !matched { throw ExpressionError.invalidExpression }
            }
        }

        while let top = stack.popLast() {
            if case .leftParen = top { throw ExpressionError.invalidExpression }
            output.append(top)
        }
        return output
    }

    private static func evalRPN(_ rpn: [Token]) throws -> Decimal {
        var stack: [Decimal] = []
        for token in rpn {
            switch token {
            case .number(let val):
                stack.append(val)
            case .op(let op):
                guard stack.count >= 2 else { throw ExpressionError.invalidExpression }
                let rhs = stack.removeLast()
                let lhs = stack.removeLast()
                switch op {
                case "+": stack.append(lhs + rhs)
                case "-": stack.append(lhs - rhs)
                case "*": stack.append(lhs * rhs)
                case "/":
                    guard rhs != 0 else { throw ExpressionError.divisionByZero }
                    stack.append(lhs / rhs)
                default: throw ExpressionError.invalidExpression
                }
            default:
                throw ExpressionError.invalidExpression
            }
        }
        guard stack.count == 1 else { throw ExpressionError.invalidExpression }
        return stack[0]
    }
}

// MARK: - 2. 淨資產、帳戶餘額與 Ticker 損益引擎

struct NetWorthSummary: Equatable {
    let liquidAssets: Decimal
    let nonLiquidAssets: Decimal
    let liabilities: Decimal

    var totalAssets: Decimal { liquidAssets + nonLiquidAssets }
    var netWorth: Decimal { liquidAssets + nonLiquidAssets - liabilities }
}

struct TickerPerformance: Equatable {
    let totalQuantity: Decimal
    let averageBuyPrice: Decimal
    let marketValue: Decimal
    let unrealizedPnL: Decimal
    let returnRatePercent: Decimal
    let isStaleOrOffline: Bool
}

struct FinanceEngine {
    static func accountBalance(
        for account: Account,
        transactions: [Transaction],
        asOf date: Date? = nil
    ) -> Decimal {
        let filtered = transactions.filter { tx in
            tx.accountId == account.id && (date == nil || tx.dateTime <= date!)
        }

        if account.isTickerAccount {
            let qty = tickerQuantity(for: account, transactions: filtered)
            let price = account.latestMarketPrice ?? account.purchasePrice ?? 0
            return qty * price
        }

        return filtered.reduce(Decimal(0)) { partial, tx in
            switch tx.kind {
            case .startingValue, .increase:
                return partial + tx.accountAmount
            case .decrease:
                return partial - tx.accountAmount
            case .adjustment:
                return partial + tx.accountAmount
            case .transfer:
                switch tx.transferRole {
                case .incoming: return partial + tx.accountAmount
                case .outgoing: return partial - tx.accountAmount
                case .none: return partial
                }
            }
        }
    }

    static func tickerQuantity(for account: Account, transactions: [Transaction]) -> Decimal {
        let derived = transactions.reduce(Decimal(0)) { qty, tx in
            let txQty: Decimal
            if let q = tx.quantity {
                txQty = q
            } else if let price = tx.unitPrice, price > 0 {
                txQty = tx.accountAmount / price
            } else {
                txQty = 0
            }

            switch tx.kind {
            case .startingValue, .increase: return qty + txQty
            case .decrease: return qty - txQty
            case .adjustment: return qty + txQty
            case .transfer:
                return tx.transferRole == .incoming ? qty + txQty : qty - txQty
            }
        }
        return derived == 0 ? (account.quantity ?? 0) : derived
    }

    static func tickerPerformance(
        for account: Account,
        transactions: [Transaction],
        now: Date = .now
    ) -> TickerPerformance? {
        guard account.isTickerAccount else { return nil }
        let accountTxs = transactions.filter { $0.accountId == account.id }

        var totalBuyCost: Decimal = 0
        var totalBuyQty: Decimal = 0
        for tx in accountTxs where tx.kind == .startingValue || tx.kind == .increase {
            let qty = tx.quantity ?? ((tx.unitPrice ?? 0) > 0 ? tx.accountAmount / tx.unitPrice! : 0)
            totalBuyCost += tx.accountAmount
            totalBuyQty += qty
        }

        let currentQty = tickerQuantity(for: account, transactions: accountTxs)
        let avgBuy = totalBuyQty > 0 ? (totalBuyCost / totalBuyQty) : (account.purchasePrice ?? 0)
        let marketPrice = account.latestMarketPrice ?? avgBuy
        let marketValue = currentQty * marketPrice
        let costBasis = currentQty * avgBuy
        let pnl = marketValue - costBasis
        let roi: Decimal = costBasis > 0 ? (pnl / costBasis) * 100 : 0

        let isStale: Bool
        if let updated = account.marketPriceUpdatedAt {
            isStale = now.timeIntervalSince(updated) > 300
        } else {
            isStale = true
        }

        return TickerPerformance(
            totalQuantity: currentQty,
            averageBuyPrice: avgBuy,
            marketValue: marketValue,
            unrealizedPnL: pnl,
            returnRatePercent: roi,
            isStaleOrOffline: isStale
        )
    }

    static func amountFromPercentChange(currentBalance: Decimal, percentChange: Decimal) -> Decimal {
        currentBalance * (percentChange / 100)
    }

    static func adjustmentDelta(currentBalance: Decimal, newValuation: Decimal) -> Decimal {
        newValuation - currentBalance
    }

    static func netWorthSummary(
        accounts: [Account],
        transactions: [Transaction],
        primaryCurrency: String,
        exchangeRatesToPrimary: [String: Decimal],
        asOf date: Date? = nil
    ) -> NetWorthSummary {
        var liquid: Decimal = 0
        var nonLiquid: Decimal = 0
        var liability: Decimal = 0

        for account in accounts {
            if account.isArchived && !account.countInTotals { continue }
            let rawBalance = accountBalance(for: account, transactions: transactions, asOf: date)
            let rate = account.currency == primaryCurrency.uppercased()
                ? Decimal(1)
                : (exchangeRatesToPrimary[account.currency] ?? Decimal(1))
            let converted = rawBalance * rate

            switch account.group {
            case .liquid: liquid += converted
            case .nonLiquid: nonLiquid += converted
            case .liability: liability += converted
            }
        }

        return NetWorthSummary(
            liquidAssets: liquid,
            nonLiquidAssets: nonLiquid,
            liabilities: liability
        )
    }
}

// MARK: - 3. 預算計算引擎

enum BudgetThreshold: String, CaseIterable, Comparable {
    case remaining50 = "50%"
    case remaining25 = "25%"
    case remaining10 = "10%"
    case remaining5  = "5%"
    case overspent   = "overspent"

    static func < (lhs: BudgetThreshold, rhs: BudgetThreshold) -> Bool {
        let order: [BudgetThreshold] = [.remaining50, .remaining25, .remaining10, .remaining5, .overspent]
        return order.firstIndex(of: lhs)! < order.firstIndex(of: rhs)!
    }
}

struct BudgetStatus: Equatable {
    let used: Decimal
    let remaining: Decimal
    let daysElapsed: Int
    let daysRemaining: Int
    let dailyAvailable: Decimal
    let dailyAverage: Decimal
    let projectedOverspend: Bool
    let triggeredThresholds: [BudgetThreshold]
}

struct BudgetEngine {
    static func shouldInclude(
        transaction tx: Transaction,
        account: Account,
        budget: Budget,
        periodStart: Date,
        periodEnd: Date
    ) -> Bool {
        guard !budget.isPaused else { return false }
        guard tx.dateTime >= periodStart && tx.dateTime <= periodEnd else { return false }
        guard tx.countInBudget else { return false }
        guard !account.isArchived else { return false }
        guard tx.kind == .decrease || tx.kind == .increase else { return false }

        switch budget.direction {
        case .expenses:
            guard tx.kind == .decrease else { return false }
        case .income:
            guard tx.kind == .increase else { return false }
        }

        switch budget.scopeType {
        case .allAccounts:
            break
        case .accountType:
            guard account.group == budget.scopeAccountGroup else { return false }
        case .accountCategory:
            guard account.categoryId == budget.scopeAccountCategoryId else { return false }
        case .specificAccount:
            guard account.id == budget.scopeAccountId else { return false }
        }

        if budget.excludeAccountIds.contains(account.id) { return false }
        if let cat = tx.categoryId, budget.excludeCategoryIds.contains(cat) { return false }
        if let sub = tx.subcategoryId, budget.excludeCategoryIds.contains(sub) { return false }
        if let m = tx.merchantId, budget.excludeMerchantIds.contains(m) { return false }

        if !budget.filterCategoryIds.isEmpty {
            let matchParent = tx.categoryId.map { budget.filterCategoryIds.contains($0) } ?? false
            let matchSub = tx.subcategoryId.map { budget.filterCategoryIds.contains($0) } ?? false
            guard matchParent || matchSub else { return false }
        }
        if !budget.filterMerchantIds.isEmpty {
            guard let m = tx.merchantId, budget.filterMerchantIds.contains(m) else { return false }
        }

        return true
    }

    static func evaluate(
        budget: Budget,
        transactions: [Transaction],
        accountsById: [UUID: Account],
        exchangeRatesToBudgetCurrency: [String: Decimal],
        periodStart: Date,
        periodEnd: Date,
        today: Date = .now,
        upcomingAmount: Decimal = 0
    ) -> BudgetStatus {
        var used: Decimal = 0

        for tx in transactions {
            guard let acc = accountsById[tx.accountId] else { continue }
            if shouldInclude(
                transaction: tx,
                account: acc,
                budget: budget,
                periodStart: periodStart,
                periodEnd: periodEnd
            ) {
                let rate = tx.currency == budget.currency
                    ? Decimal(1)
                    : (exchangeRatesToBudgetCurrency[tx.currency] ?? Decimal(1))
                used += tx.amount * rate
            }
        }

        if budget.includeUpcoming {
            used += upcomingAmount
        }

        let remaining = budget.limitAmount - used
        let cal = Calendar.current
        let clampedToday = min(max(today, periodStart), periodEnd)
        let daysElapsed = max(1, cal.dateComponents([.day], from: periodStart, to: clampedToday).day ?? 1)
        let daysRemaining = max(1, cal.dateComponents([.day], from: clampedToday, to: periodEnd).day ?? 1)

        let dailyAvailable = remaining / Decimal(daysRemaining)
        let dailyAverage = used / Decimal(daysElapsed)
        let projectedOverspend = dailyAverage > dailyAvailable || remaining < 0

        var thresholds: [BudgetThreshold] = []
        if budget.limitAmount > 0 && budget.notifyEnabled && !budget.isPaused {
            let ratio = remaining / budget.limitAmount
            if ratio <= Decimal(string: "0.50")! { thresholds.append(.remaining50) }
            if ratio <= Decimal(string: "0.25")! { thresholds.append(.remaining25) }
            if ratio <= Decimal(string: "0.10")! { thresholds.append(.remaining10) }
            if ratio <= Decimal(string: "0.05")! { thresholds.append(.remaining5) }
            if remaining < 0 { thresholds.append(.overspent) }
        }

        return BudgetStatus(
            used: used,
            remaining: remaining,
            daysElapsed: daysElapsed,
            daysRemaining: daysRemaining,
            dailyAvailable: dailyAvailable,
            dailyAverage: dailyAverage,
            projectedOverspend: projectedOverspend,
            triggeredThresholds: thresholds
        )
    }
}

// MARK: - 4. 轉帳配對、邊界規則與搜尋工具

enum TransactionRuleError: Error, Equatable {
    case cannotMoveStartingValue
    case cannotChangeTickerCurrency
    case invalidSameAccountTransfer
}

struct TransferService {
    static func makeTransferPair(
        from source: Account,
        to destination: Account,
        sourceAmount: Decimal,
        destinationAmount: Decimal,
        sourceToPrimaryRate: Decimal,
        destinationToPrimaryRate: Decimal,
        dateTime: Date = .now,
        note: String = ""
    ) throws -> (outgoing: Transaction, incoming: Transaction) {
        guard source.id != destination.id else {
            throw TransactionRuleError.invalidSameAccountTransfer
        }
        let pairId = UUID()

        let outgoing = Transaction(
            accountId: source.id,
            kind: .transfer,
            transferRole: .outgoing,
            amount: sourceAmount,
            currency: source.currency,
            accountAmount: sourceAmount,
            primaryAmount: sourceAmount * sourceToPrimaryRate,
            exchangeRateSnapshot: sourceToPrimaryRate,
            note: note,
            dateTime: dateTime,
            countInBudget: false,
            transferPairId: pairId
        )

        let incoming = Transaction(
            accountId: destination.id,
            kind: .transfer,
            transferRole: .incoming,
            amount: destinationAmount,
            currency: destination.currency,
            accountAmount: destinationAmount,
            primaryAmount: destinationAmount * destinationToPrimaryRate,
            exchangeRateSnapshot: destinationToPrimaryRate,
            note: note,
            dateTime: dateTime,
            countInBudget: false,
            transferPairId: pairId
        )

        return (outgoing, incoming)
    }

    static func validateMove(_ transaction: Transaction) throws {
        if transaction.kind == .startingValue {
            throw TransactionRuleError.cannotMoveStartingValue
        }
    }

    static func validateCurrencyChange(for account: Account) throws {
        if account.isTickerAccount {
            throw TransactionRuleError.cannotChangeTickerCurrency
        }
    }

    static func pairedTransaction(
        for target: Transaction,
        in allTransactions: [Transaction]
    ) -> Transaction? {
        guard target.kind == .transfer, let pairId = target.transferPairId else { return nil }
        return allTransactions.first { $0.transferPairId == pairId && $0.id != target.id }
    }

    static func matchesAmountQuery(_ amount: Decimal, query: String) -> Bool {
        let normalizedQuery = query
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else { return false }

        let absString = NSDecimalNumber(decimal: abs(amount)).stringValue
        return absString.hasPrefix(normalizedQuery)
    }
}
