import SwiftUI

struct CalculatorKeypadView: View {
    @Binding var expression: String
    @Binding var isPercentMode: Bool
    var allowPercentMode: Bool = false

    private let rows: [[String]] = [
        ["7", "8", "9", "÷"],
        ["4", "5", "6", "×"],
        ["1", "2", "3", "-"],
        [".", "0", "⌫", "+"]
    ]

    private let operatorKeys: Set<String> = ["+", "-", "×", "÷"]
    private let operatorChars: Set<Character> = ["+", "-", "×", "÷", "*", "/"]

    var evaluatedValue: Decimal? {
        try? ExpressionEvaluator.evaluate(expression)
    }

    private var hasOperator: Bool {
        expression.contains { operatorChars.contains($0) }
    }

    var body: some View {
        VStack(spacing: 8) {
            topActionRow
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { key in
                        keyButton(key)
                    }
                }
            }
        }
    }

    private var topActionRow: some View {
        let percentBg: Color = isPercentMode ? Color.accentColor : Color.secondary.opacity(0.15)
        let percentFg: Color = isPercentMode ? Color.white : Color.primary

        return HStack {
            if allowPercentMode {
                Button {
                    isPercentMode.toggle()
                } label: {
                    Text(isPercentMode ? "% 百分比模式" : "%")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(percentBg, in: Capsule())
                        .foregroundStyle(percentFg)
                }
                .buttonStyle(.plain)
            }
            Spacer()
            if let val = evaluatedValue, hasOperator {
                Text("= \(NSDecimalNumber(decimal: val).stringValue)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.secondary)
            }
            Button("C") { expression = "" }
                .font(.subheadline.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.secondary.opacity(0.15), in: Capsule())
                .buttonStyle(.plain)
        }
    }

    private func keyButton(_ key: String) -> some View {
        let bgColor: Color = operatorKeys.contains(key)
            ? Color.accentColor.opacity(0.15)
            : Color.secondary.opacity(0.1)

        return Button {
            handleKey(key)
        } label: {
            Text(key)
                .font(.title3.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(bgColor, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func handleKey(_ key: String) {
        if key == "⌫" {
            if !expression.isEmpty { expression.removeLast() }
            return
        }
        expression.append(key)
    }
}
