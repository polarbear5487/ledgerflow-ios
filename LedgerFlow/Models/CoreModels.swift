import Foundation
import SwiftData

// MARK: - Enums

enum AccountGroup: String, Codable, CaseIterable {
    case liquid       // 流動資產
    case nonLiquid    // 非流動資產
    case liability    // 負債
}

enum TransactionKind: String, Codable, CaseIterable {
    case increase       // 收入；在負債帳戶代表 newDebt（新增債務）
    case decrease       // 支出；在負債帳戶代表 payment（還款）
    case transfer       // 轉帳（需搭配 transferRole）
    case startingValue  // 起始值（不可移至他帳戶）
    case adjustment     // 估值調整（Update Value 產生，可正可負）
}

enum TransferRole: String, Codable {
    case outgoing       // 轉出端（減少餘額）
    case incoming       // 轉入端（增加餘額）
}

enum CategoryScope: String, Codable {
    case account
    case transaction
}

enum BudgetDirection: String, Codable {
    case expenses
    case income
}

enum BudgetResetPeriod: String, Codable {
    case weekly, monthly, yearly, custom
}

enum BudgetScopeType: String, Codable {
    case allAccounts
    case accountType
    case accountCategory
    case specificAccount
}

enum GoalTrackBasis: String, Codable {
    case totalNetWorth
    case specificAccount
}

enum RecurringFrequency: String, Codable {
    case daily, weekly, biweekly, monthly, quarterly, yearly, biennial, custom
}

enum CustomIntervalUnit: String, Codable {
    case day, week, month, year
}

enum PeriodMode: String, Codable {
    case last      // 從今天往回推（如最近 30 天）
    case calendar  // 依日曆區間（本月至今）
}

// MARK: - 1. Account 帳戶

@Model
final class Account {
    @Attribute(.unique) var id: UUID
    var group: AccountGroup
    var categoryId: UUID
    var name: String
    var icon: String
    var iconColor: String
    var currency: String
    var tickerSymbol: String?
    var purchasePrice: Decimal?
    var quantity: Decimal?
    var latestMarketPrice: Decimal?
    var latestNav: Decimal?
    var marketPriceUpdatedAt: Date?
    var balanceDate: Date
    var isArchived: Bool
    var countInTotals: Bool
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        group: AccountGroup,
        categoryId: UUID,
        name: String,
        icon: String = "banknote",
        iconColor: String = "#0A84FF",
        currency: String = "TWD",
        tickerSymbol: String? = nil,
        purchasePrice: Decimal? = nil,
        quantity: Decimal? = nil,
        latestMarketPrice: Decimal? = nil,
        latestNav: Decimal? = nil,
        balanceDate: Date = .now,
        isArchived: Bool = false,
        countInTotals: Bool = true,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.group = group
        self.categoryId = categoryId
        self.name = name
        self.icon = icon
        self.iconColor = iconColor
        self.currency = currency.uppercased()
        self.tickerSymbol = tickerSymbol
        self.purchasePrice = purchasePrice
        self.quantity = quantity
        self.latestMarketPrice = latestMarketPrice
        self.latestNav = latestNav
        self.balanceDate = balanceDate
        self.isArchived = isArchived
        self.countInTotals = countInTotals
        self.sortOrder = sortOrder
        self.createdAt = .now
        self.updatedAt = .now
    }

    var isTickerAccount: Bool {
        guard let symbol = tickerSymbol else { return false }
        return !symbol.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - 2. Transaction 交易

@Model
final class Transaction {
    @Attribute(.unique) var id: UUID
    var accountId: UUID
    var kind: TransactionKind
    var transferRole: TransferRole?
    var amount: Decimal
    var currency: String
    var accountAmount: Decimal
    var primaryAmount: Decimal
    var exchangeRateSnapshot: Decimal
    var percentChange: Decimal?
    var categoryId: UUID?
    var subcategoryId: UUID?
    var merchantId: UUID?
    var note: String
    var dateTime: Date
    var placeId: UUID?
    var receiptId: UUID?
    var countInBudget: Bool
    var transferPairId: UUID?
    var recurringId: UUID?
    var unitPrice: Decimal?
    var quantity: Decimal?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        accountId: UUID,
        kind: TransactionKind,
        transferRole: TransferRole? = nil,
        amount: Decimal,
        currency: String,
        accountAmount: Decimal? = nil,
        primaryAmount: Decimal? = nil,
        exchangeRateSnapshot: Decimal = 1,
        percentChange: Decimal? = nil,
        categoryId: UUID? = nil,
        subcategoryId: UUID? = nil,
        merchantId: UUID? = nil,
        note: String = "",
        dateTime: Date = .now,
        placeId: UUID? = nil,
        receiptId: UUID? = nil,
        countInBudget: Bool = true,
        transferPairId: UUID? = nil,
        recurringId: UUID? = nil,
        unitPrice: Decimal? = nil,
        quantity: Decimal? = nil
    ) {
        self.id = id
        self.accountId = accountId
        self.kind = kind
        self.transferRole = transferRole
        self.amount = amount
        self.currency = currency.uppercased()
        self.accountAmount = accountAmount ?? amount
        self.primaryAmount = primaryAmount ?? (amount * exchangeRateSnapshot)
        self.exchangeRateSnapshot = exchangeRateSnapshot
        self.percentChange = percentChange
        self.categoryId = categoryId
        self.subcategoryId = subcategoryId
        self.merchantId = merchantId
        self.note = note
        self.dateTime = dateTime
        self.placeId = placeId
        self.receiptId = receiptId
        self.countInBudget = countInBudget
        self.transferPairId = transferPairId
        self.recurringId = recurringId
        self.unitPrice = unitPrice
        self.quantity = quantity
        self.createdAt = .now
        self.updatedAt = .now
    }
}

// MARK: - 3. Category / 4. Merchant / 5. Place / Receipt

@Model
final class Category {
    @Attribute(.unique) var id: UUID
    var name: String
    var parentId: UUID?
    var scope: CategoryScope
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        parentId: UUID? = nil,
        scope: CategoryScope,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.parentId = parentId
        self.scope = scope
        self.sortOrder = sortOrder
        self.createdAt = .now
        self.updatedAt = .now
    }
}

@Model
final class Merchant {
    @Attribute(.unique) var id: UUID
    var name: String
    var defaultCategoryId: UUID?
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), name: String, defaultCategoryId: UUID? = nil) {
        self.id = id
        self.name = name
        self.defaultCategoryId = defaultCategoryId
        self.createdAt = .now
        self.updatedAt = .now
    }
}

@Model
final class Place {
    @Attribute(.unique) var id: UUID
    var name: String
    var latitude: Double
    var longitude: Double
    var address: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        latitude: Double,
        longitude: Double,
        address: String? = nil
    ) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.createdAt = .now
        self.updatedAt = .now
    }
}

@Model
final class Receipt {
    @Attribute(.unique) var id: UUID
    var transactionId: UUID
    var localFileNames: [String]
    var ocrMerchant: String?
    var ocrTotal: Decimal?
    var ocrDate: Date?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        transactionId: UUID,
        localFileNames: [String] = [],
        ocrMerchant: String? = nil,
        ocrTotal: Decimal? = nil,
        ocrDate: Date? = nil
    ) {
        self.id = id
        self.transactionId = transactionId
        self.localFileNames = Array(localFileNames.prefix(5))
        self.ocrMerchant = ocrMerchant
        self.ocrTotal = ocrTotal
        self.ocrDate = ocrDate
        self.createdAt = .now
        self.updatedAt = .now
    }
}

// MARK: - 6. Budget / 7. Goal / 8. Recurring

@Model
final class Budget {
    @Attribute(.unique) var id: UUID
    var name: String
    var limitAmount: Decimal
    var currency: String
    var direction: BudgetDirection
    var resetPeriod: BudgetResetPeriod
    var resetDay: Int
    var customStartDate: Date?
    var customEndDate: Date?
    var scopeType: BudgetScopeType
    var scopeAccountGroup: AccountGroup?
    var scopeAccountCategoryId: UUID?
    var scopeAccountId: UUID?
    var filterCategoryIds: [UUID]
    var filterMerchantIds: [UUID]
    var excludeAccountIds: [UUID]
    var excludeCategoryIds: [UUID]
    var excludeMerchantIds: [UUID]
    var notifyEnabled: Bool
    var isPaused: Bool
    var includeUpcoming: Bool
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        limitAmount: Decimal,
        currency: String = "TWD",
        direction: BudgetDirection = .expenses,
        resetPeriod: BudgetResetPeriod = .monthly,
        resetDay: Int = 1,
        customStartDate: Date? = nil,
        customEndDate: Date? = nil,
        scopeType: BudgetScopeType = .allAccounts,
        scopeAccountGroup: AccountGroup? = nil,
        scopeAccountCategoryId: UUID? = nil,
        scopeAccountId: UUID? = nil,
        filterCategoryIds: [UUID] = [],
        filterMerchantIds: [UUID] = [],
        excludeAccountIds: [UUID] = [],
        excludeCategoryIds: [UUID] = [],
        excludeMerchantIds: [UUID] = [],
        notifyEnabled: Bool = true,
        isPaused: Bool = false,
        includeUpcoming: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.limitAmount = limitAmount
        self.currency = currency.uppercased()
        self.direction = direction
        self.resetPeriod = resetPeriod
        self.resetDay = resetDay
        self.customStartDate = customStartDate
        self.customEndDate = customEndDate
        self.scopeType = scopeType
        self.scopeAccountGroup = scopeAccountGroup
        self.scopeAccountCategoryId = scopeAccountCategoryId
        self.scopeAccountId = scopeAccountId
        self.filterCategoryIds = filterCategoryIds
        self.filterMerchantIds = filterMerchantIds
        self.excludeAccountIds = excludeAccountIds
        self.excludeCategoryIds = excludeCategoryIds
        self.excludeMerchantIds = excludeMerchantIds
        self.notifyEnabled = notifyEnabled
        self.isPaused = isPaused
        self.includeUpcoming = includeUpcoming
        self.sortOrder = sortOrder
        self.createdAt = .now
        self.updatedAt = .now
    }
}

@Model
final class Goal {
    @Attribute(.unique) var id: UUID
    var name: String
    var targetAmount: Decimal
    var trackBasis: GoalTrackBasis
    var accountId: UUID?
    var startDate: Date
    var targetDate: Date?
    var photoFileName: String?
    var isCompleted: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        targetAmount: Decimal,
        trackBasis: GoalTrackBasis,
        accountId: UUID? = nil,
        startDate: Date = .now,
        targetDate: Date? = nil,
        photoFileName: String? = nil,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.targetAmount = targetAmount
        self.trackBasis = trackBasis
        self.accountId = accountId
        self.startDate = startDate
        self.targetDate = targetDate
        self.photoFileName = photoFileName
        self.isCompleted = isCompleted
        self.createdAt = .now
        self.updatedAt = .now
    }
}

@Model
final class RecurringTransaction {
    @Attribute(.unique) var id: UUID
    var frequency: RecurringFrequency
    var customInterval: Int
    var customUnit: CustomIntervalUnit
    var accountId: UUID
    var direction: TransactionKind
    var amount: Decimal
    var percentChange: Decimal?
    var categoryId: UUID?
    var merchantId: UUID?
    var note: String
    var startDate: Date
    var endDate: Date?
    var lastMaterializedDate: Date?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        frequency: RecurringFrequency,
        customInterval: Int = 1,
        customUnit: CustomIntervalUnit = .month,
        accountId: UUID,
        direction: TransactionKind,
        amount: Decimal,
        percentChange: Decimal? = nil,
        categoryId: UUID? = nil,
        merchantId: UUID? = nil,
        note: String = "",
        startDate: Date = .now,
        endDate: Date? = nil
    ) {
        self.id = id
        self.frequency = frequency
        self.customInterval = max(1, customInterval)
        self.customUnit = customUnit
        self.accountId = accountId
        self.direction = direction
        self.amount = amount
        self.percentChange = percentChange
        self.categoryId = categoryId
        self.merchantId = merchantId
        self.note = note
        self.startDate = startDate
        self.endDate = endDate
        self.createdAt = .now
        self.updatedAt = .now
    }
}
