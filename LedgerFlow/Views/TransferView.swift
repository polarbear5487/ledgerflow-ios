import SwiftUI
import SwiftData

struct TransferView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    @Query(sort: \Account.sortOrder) private var accounts: [Account]

    let sourceAccount: Account

    @State private var destinationId: UUID?
    @State private var amountExpression: String = ""
    @State private var isPercentDummy: Bool = false
    @State private var dateTime: Date = .now
    @State private var note: String = ""
    @State private var errorMessage: String?

    private var availableDestinations: [Account] {
        accounts.filter { $0.id != sourceAccount.id && !$0.isArchived }
    }

    private var destinationAccount: Account? {
        availableDestinations.first { $0.id == destinationId }
    }

    private var canTransfer: Bool {
        destinationAccount != nil && !amountExpression.isEmpty
    }

    private var isErrorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("轉帳帳戶") {
                    LabeledContent("轉出帳戶", value: "\(sourceAccount.name) (\(sourceAccount.currency))")
                    Picker("轉入帳戶", selection: $destinationId) {
                        ForEach(availableDestinations, id: \.id) { acc in
                            Text("\(acc.name) (\(acc.currency))").tag(Optional(acc.id))
                        }
                    }
                }

                Section("金額與匯率") {
                    HStack {
                        Text("轉出金額 (\(sourceAccount.currency))")
                        Spacer()
                        Text(amountExpression.isEmpty ? "0" : amountExpression)
                            .font(.title3.bold().monospacedDigit())
                    }
                    if let dest = destinationAccount, dest.currency != sourceAccount.currency {
                        let rate = settings.rate(from: sourceAccount.currency, to: dest.currency)
                        let srcVal = (try? ExpressionEvaluator.evaluate(amountExpression)) ?? 0
                        LabeledContent("換算入帳 (\(dest.currency))", value: MoneyFormat.string(srcVal * rate, currency: dest.currency))
                    }
                    CalculatorKeypadView(expression: $amountExpression, isPercentMode: $isPercentDummy)
                }

                Section("備註與時間") {
                    DatePicker("日期", selection: $dateTime)
                    TextField("備註（選填）", text: $note)
                }
            }
            .navigationTitle("帳戶轉帳")
            .onAppear { destinationId = availableDestinations.first?.id }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("確認轉帳") { executeTransfer() }
                        .disabled(!canTransfer)
                }
            }
            .alert("轉帳失敗", isPresented: isErrorPresented) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func executeTransfer() {
        guard let dest = destinationAccount,
              let srcAmount = try? ExpressionEvaluator.evaluate(amountExpression),
              srcAmount > 0 else {
            errorMessage = "請輸入大於 0 的金額。"
            return
        }
        let crossRate = settings.rate(from: sourceAccount.currency, to: dest.currency)
        let destAmount = srcAmount * crossRate

        do {
            let pair = try TransferService.makeTransferPair(
                from: sourceAccount,
                to: dest,
                sourceAmount: srcAmount,
                destinationAmount: destAmount,
                sourceToPrimaryRate: settings.rate(from: sourceAccount.currency, to: settings.primaryCurrency),
                destinationToPrimaryRate: settings.rate(from: dest.currency, to: settings.primaryCurrency),
                dateTime: dateTime,
                note: note
            )
            context.insert(pair.outgoing)
            context.insert(pair.incoming)
            dismiss()
        } catch {
            errorMessage = "轉出與轉入帳戶不可相同。"
        }
    }
}
