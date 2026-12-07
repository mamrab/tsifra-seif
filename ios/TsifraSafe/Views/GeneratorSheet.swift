import SwiftUI

/// Генератор паролей. С onUse пароль подставляется в запись, без него копируется в буфер.
struct GeneratorSheet: View {
    var clipboardSeconds = 30
    var onUse: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var options = PasswordGenerator.Options()
    @State private var password = ""
    @State private var copied = false

    init(clipboardSeconds: Int = 30, onUse: ((String) -> Void)? = nil) {
        self.clipboardSeconds = clipboardSeconds
        self.onUse = onUse
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(password)
                        .font(.title3.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    let bits = PasswordGenerator.bits(options)
                    LabeledContent("Стойкость", value: "\(PasswordGenerator.label(bits: bits)), \(bits) бит")
                }

                Section("Параметры") {
                    Stepper("Длина: \(options.length)", value: $options.length, in: 4...64)
                    Toggle("Заглавные A–Z", isOn: $options.uppercase)
                    Toggle("Строчные a–z", isOn: $options.lowercase)
                    Toggle("Цифры 0–9", isOn: $options.digits)
                    Toggle("Символы !@#", isOn: $options.symbols)
                }

                Section {
                    if let onUse {
                        Button("Использовать") {
                            onUse(password)
                            dismiss()
                        }
                    } else {
                        Button(copied ? "Скопировано" : "Скопировать") {
                            Clipboard.copy(password, clearAfter: clipboardSeconds)
                            copied = true
                        }
                    }
                }
            }
            .navigationTitle("Генератор")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Ещё", systemImage: "arrow.clockwise", action: regenerate)
                }
            }
            .onAppear(perform: regenerate)
            .onChange(of: options) { regenerate() }
        }
    }

    private func regenerate() {
        password = PasswordGenerator.generate(options)
        copied = false
    }
}
