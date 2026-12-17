import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum Clipboard {
    @MainActor
    static func copy(_ text: String, clearAfter seconds: Int) {
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: text]],
            options: [
                .localOnly: true,
                .expirationDate: Date().addingTimeInterval(TimeInterval(seconds)),
            ]
        )
        UIAccessibility.post(notification: .announcement, argument: "Скопировано на \(seconds) с")
    }
}

extension VaultItemType {
    var color: Color {
        switch self {
        case .password: .accentColor
        case .cryptoWallet: .orange
        case .secureNote: .indigo
        case .paymentCard: .teal
        case .serverKey: .purple
        }
    }
}

struct TypeIcon: View {
    let type: VaultItemType
    @ScaledMetric(relativeTo: .body) private var size = 40.0

    var body: some View {
        let side = min(size, 56)
        Image(systemName: type.icon)
            .font(.system(size: side * 0.46, weight: .semibold))
            .foregroundStyle(type.color)
            .frame(width: side, height: side)
            .background(type.color.opacity(0.13), in: .rect(cornerRadius: side * 0.30))
            .accessibilityHidden(true)
    }
}

struct VaultMark: View {
    var size: CGFloat = 112

    var body: some View {
        Image("VaultMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Идентификатор меняется при повторном нажатии, продлевая показ отметки.
struct CopySecretButton: View {
    let title: String
    let value: String
    let seconds: Int
    @State private var receipt: UUID?

    var body: some View {
        Button {
            Clipboard.copy(value, clearAfter: seconds)
            receipt = UUID()
        } label: {
            Image(systemName: receipt == nil ? "doc.on.doc" : "checkmark")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(value.isEmpty)
        .accessibilityLabel(receipt == nil ? "Копировать поле «\(title)»" : "Скопировано")
        .onChange(of: value) { receipt = nil }
        .task(id: receipt) {
            guard receipt != nil else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            receipt = nil
        }
    }
}

struct SecretField: View {
    let title: String
    @Binding var text: String
    let clipboardSeconds: Int

    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                Group {
                    if isVisible {
                        TextField(title, text: $text, axis: .vertical)
                            .lineLimit(1...4)
                    } else {
                        SecureField(title, text: $text)
                    }
                }
                .font(.body.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .privacySensitive()

                Button {
                    isVisible.toggle()
                } label: {
                    Image(systemName: isVisible ? "eye.slash" : "eye")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isVisible ? "Скрыть поле «\(title)»" : "Показать поле «\(title)»")

                CopySecretButton(title: title, value: text, seconds: clipboardSeconds)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { isVisible = false }
        }
    }
}

/// Каждый отдельный sheet рисуется поверх корневого экрана и требует своей обложки.
private struct PrivacyCover: ViewModifier {
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(phase != .active)
            .overlay {
                if phase != .active {
                    ZStack {
                        Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                        VaultMark()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Цифра-Сейф")
                }
            }
    }
}

extension Binding where Value == String? {
    var orEmpty: Binding<String> {
        Binding<String>(
            get: { wrappedValue ?? "" },
            set: { wrappedValue = $0.isEmpty ? nil : $0 }
        )
    }
}

extension View {
    func coveredWhenInactive() -> some View {
        modifier(PrivacyCover())
    }

    /// Liquid Glass оставляем интерактивным элементам. Содержимое форм непрозрачно.
    @ViewBuilder
    func primaryVaultAction() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
        #else
        buttonStyle(.borderedProminent)
        #endif
    }

    /// На iOS 27 блокировка остаётся в панели даже в узком окне.
    func lockAction(_ lock: @escaping () -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: vaultLockPlacement) {
                Button("Заблокировать сейф", systemImage: "lock.fill", action: lock)
            }
        }
    }

    private var vaultLockPlacement: ToolbarItemPlacement {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return .topBarPinnedTrailing }
        #endif
        return .topBarTrailing
    }

    func messageAlert(_ text: Binding<String?>) -> some View {
        alert(
            text.wrappedValue ?? "",
            isPresented: Binding(
                get: { text.wrappedValue != nil },
                set: { if !$0 { text.wrappedValue = nil } }
            )
        ) {
            Button("ОК", role: .cancel) {}
        }
    }
}
