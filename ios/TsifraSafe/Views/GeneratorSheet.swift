import SwiftUI

/// Вкладка копирует результат, а из карточки пароль попадает прямо в черновик.
struct GeneratorSheet: View {
    var clipboardSeconds = 30
    var lock: (() -> Void)?
    var onUse: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var options = PasswordGenerator.Options()
    @State private var password = ""
    @State private var copied = false

    private var bits: Int { PasswordGenerator.bits(options) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(password)
                            .font(.title2.monospaced().weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .privacySensitive()
                            .accessibilityLabel("Новый пароль")
                            .accessibilityValue(Text(password).speechSpellsOutCharacters())
                        VStack(spacing: 8) {
                            ProgressView(value: Double(min(bits, 100)), total: 100)
                                .tint(bits < 50 ? .red : bits < 80 ? .orange : .green)
                                .accessibilityHidden(true)
                            LabeledContent(PasswordGenerator.label(bits: bits), value: "≈ \(bits) бит")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                    Button(action: usePassword) {
                        Label(actionTitle, systemImage: onUse != nil ? "checkmark" : copied ? "checkmark.circle.fill" : "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .primaryVaultAction()
                    .controlSize(.large)
                    .disabled(password.isEmpty)
                    .accessibilityIdentifier("generator.use")
                } footer: {
                    if onUse == nil {
                        Text("Буфер обмена очистится через \(clipboardSeconds) с после копирования.")
                    }
                }

                Section {
                    Stepper(value: $options.length, in: 4...64) {
                        LabeledContent("Длина", value: "\(options.length)").monospacedDigit()
                    }
                    Slider(value: Binding(
                        get: { Double(options.length) },
                        set: { options.length = Int($0) }
                    ), in: 4...64, step: 1)
                    .accessibilityLabel("Длина пароля")
                    .accessibilityValue("\(options.length)")
                }

                Section {
                    alphabet("Заглавные буквы", example: "A–Z", isOn: $options.uppercase)
                    alphabet("Строчные буквы", example: "a–z", isOn: $options.lowercase)
                    alphabet("Цифры", example: "0–9", isOn: $options.digits)
                    alphabet("Символы", example: "!@#", isOn: $options.symbols)
                } header: {
                    Text("Состав пароля")
                } footer: {
                    Text("Выберите хотя бы один набор. Оценка стойкости зависит от длины и размера алфавита.")
                }
            }
            .navigationTitle("Генератор")
            .navigationBarTitleDisplayMode(onUse == nil ? .large : .inline)
            .toolbar {
                if let lock {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Заблокировать сейф", systemImage: "lock.fill", action: lock)
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") { dismiss() }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Новый пароль", systemImage: "arrow.clockwise", action: regenerate)
                        .accessibilityIdentifier("generator.refresh")
                }
            }
            .onAppear(perform: regenerate)
            .onChange(of: options) { regenerate() }
            .onDisappear { password = "" }
        }
        .coveredWhenInactive()
    }

    private var actionTitle: String {
        if onUse != nil { return "Использовать пароль" }
        return copied ? "Скопировано" : "Скопировать пароль"
    }

    private func alphabet(_ title: String, example: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack {
                Text(title)
                Spacer()
                Text(example).font(.callout.monospaced()).foregroundStyle(.secondary)
            }
        }
        .disabled(isOn.wrappedValue && PasswordGenerator.charsets(options).count == 1)
    }

    private func usePassword() {
        if let onUse {
            onUse(password)
            dismiss()
        } else {
            Clipboard.copy(password, clearAfter: clipboardSeconds)
            copied = true
        }
    }

    private func regenerate() {
        password = PasswordGenerator.generate(options)
        copied = false
    }
}
