import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Копирует только на это устройство (без Universal Clipboard) и стирает через заданное время
enum Clipboard {
    static func copy(_ text: String, clearAfter seconds: Int) {
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: text]],
            options: [
                .localOnly: true,
                .expirationDate: Date().addingTimeInterval(TimeInterval(seconds)),
            ]
        )
    }
}

extension VaultItemType {
    var color: Color {
        switch self {
        case .password: .blue
        case .cryptoWallet: .orange
        case .secureNote: .yellow
        case .paymentCard: .green
        case .serverKey: .purple
        }
    }
}

/// Иконка типа записи: белый символ на цветном квадрате, как в «Настройках» iOS
struct TypeIcon: View {
    let type: VaultItemType

    var body: some View {
        Image(systemName: type.icon)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(type.color, in: .rect(cornerRadius: 7))
    }
}

/// Поле для секрета с кнопкой «показать / скрыть»
struct SecretField: View {
    let title: String
    @Binding var text: String
    @State private var isVisible = false

    var body: some View {
        HStack {
            Group {
                if isVisible {
                    TextField(title, text: $text)
                } else {
                    SecureField(title, text: $text)
                }
            }
            .font(.body.monospaced())
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Button {
                isVisible.toggle()
            } label: {
                Image(systemName: isVisible ? "eye.slash" : "eye")
            }
            .buttonStyle(.borderless)
        }
    }
}

/// Экран-заглушка, пока приложение в фоне
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.background)
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
        }
        .ignoresSafeArea()
    }
}

extension Binding where Value == String? {
    /// Связывает необязательную строку с TextField: пустая строка превращается в nil
    var orEmpty: Binding<String> {
        Binding<String>(
            get: { wrappedValue ?? "" },
            set: { wrappedValue = $0.isEmpty ? nil : $0 }
        )
    }
}

extension View {
    /// Показывает alert с текстом, пока text не nil
    func messageAlert(_ text: Binding<String?>) -> some View {
        alert(
            text.wrappedValue ?? "",
            isPresented: Binding(
                get: { text.wrappedValue != nil },
                set: { if !$0 { text.wrappedValue = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        }
    }
}
