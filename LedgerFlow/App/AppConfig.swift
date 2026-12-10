import Foundation
import Observation
import SwiftUI
import SwiftData

@Observable
final class AppSettings {
    var primaryCurrency: String = "TWD"
    var periodMode: PeriodMode = .calendar
    var hidePercentages: Bool = false
    var isProUnlocked: Bool = true

    var exchangeRatesToPrimary: [String: Decimal] = [
        "TWD": 1,
        "USD": Decimal(string: "32.5")!,
        "JPY": Decimal(string: "0.215")!,
        "EUR": Decimal(string: "34.8")!,
        "HKD": Decimal(string: "4.18")!,
        "GBP": Decimal(string: "41.2")!
    ]

    static let supportedCurrencies = ["TWD", "USD", "JPY", "EUR", "HKD", "GBP"]

    func rate(from source: String, to target: String) -> Decimal {
        let src = source.uppercased()
        let dst = target.uppercased()
        if src == dst { return 1 }
        let srcToPrimary = exchangeRatesToPrimary[src] ?? 1
        let dstToPrimary = exchangeRatesToPrimary[dst] ?? 1
        guard dstToPrimary != 0 else { return 1 }
        return srcToPrimary / dstToPrimary
    }
}

enum MoneyFormat {
    static func string(_ value: Decimal, currency: String, masked: Bool = false) -> String {
        if masked { return "••••••" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        formatter.maximumFractionDigits = (currency == "TWD" || currency == "JPY") ? 0 : 2
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(currency) \(value)"
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

enum SeedDataService {
    static func seedDefaultCategoriesIfNeeded(context: ModelContext) {
        let descriptor = FetchDescriptor<Category>()
        let existingCount = (try? context.fetchCount(descriptor)) ?? 0
        guard existingCount == 0 else { return }

        let accountDefaults = [
            "現金", "銀行帳戶", "信用卡", "股票", "ETF", "加密貨幣",
            "房地產", "汽車", "收藏品", "房貸", "貸款", "信用卡債"
        ]
        for (idx, name) in accountDefaults.enumerated() {
            context.insert(Category(name: name, scope: .account, sortOrder: idx))
        }

        let txDefaults = ["餐飲", "交通", "購物", "居住", "娛樂", "醫療", "日用", "薪資", "投資收益"]
        for (idx, name) in txDefaults.enumerated() {
            context.insert(Category(name: name, scope: .transaction, sortOrder: idx))
        }
        try? context.save()
    }
}
