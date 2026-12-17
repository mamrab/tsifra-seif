import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var vault: CryptoVaultService

    @State private var settings: VaultSettings
    @State private var biometricsOn = BiometricUnlock.isEnabled
    @State private var showImporter = false
    @State private var importedFile: Data?
    @State private var confirmReset = false
    @State private var alertText: String?

    // Один запрос пароля на три случая
    enum PasswordRequest { case enableBiometrics, importBackup, changePassword }
    @State private var request = PasswordRequest.enableBiometrics
    @State private var showPasswordRequest = false
    @State private var passwordInput = ""
    @State private var passwordRepeat = ""

    init(vault: CryptoVaultService) {
        self.vault = vault
        _settings = State(initialValue: vault.data.settings)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Безопасность") {
                    if BiometricUnlock.isAvailable {
                        Toggle(BiometricUnlock.kind.name, isOn: Binding(
                            get: { biometricsOn },
                            set: { on in
                                if on {
                                    ask(.enableBiometrics)
                                } else {
                                    BiometricUnlock.disable()
                                    biometricsOn = false
                                }
                            }
                        ))
                    }
                    Picker("Автоблокировка", selection: $settings.autoLockMinutes) {
                        Text("Сразу").tag(0)
                        Text("1 мин").tag(1)
                        Text("5 мин").tag(5)
                        Text("15 мин").tag(15)
                    }
                    Picker("Очищать буфер через", selection: $settings.clipboardClearSeconds) {
                        Text("30 сек").tag(30)
                        Text("1 мин").tag(60)
                        Text("2 мин").tag(120)
                    }
                    Button("Сменить мастер-пароль") { ask(.changePassword) }
                }

                Section {
                    ShareLink(item: vault.fileURL) {
                        Label("Экспорт", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("Импорт", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("Резервная копия")
                } footer: {
                    Text("Файл зашифрован мастер-паролем. Импорт заменяет текущие записи.")
                }

                Section {
                    Button("Удалить сейф", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
            .onChange(of: settings) { _, newValue in
                do {
                    try vault.updateSettings(newValue)
                } catch {
                    alertText = error.localizedDescription
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
                do {
                    let url = try result.get()
                    let hasAccess = url.startAccessingSecurityScopedResource()
                    defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                    importedFile = try Data(contentsOf: url)
                    ask(.importBackup)
                } catch {
                    alertText = error.localizedDescription
                }
            }
            .alert(requestTitle, isPresented: $showPasswordRequest) {
                SecureField("Пароль", text: $passwordInput)
                if request == .changePassword {
                    SecureField("Повторите пароль", text: $passwordRepeat)
                }
                Button("Отмена", role: .cancel) {}
                Button("OK") { Task { await handlePassword() } }
            }
            .confirmationDialog("Удалить сейф?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Удалить все записи", role: .destructive) {
                    do { try vault.reset() } catch { alertText = error.localizedDescription }
                }
            } message: {
                Text("Записи будут стёрты с этого iPhone без возможности восстановления.")
            }
            .messageAlert($alertText)
        }
    }

    private var requestTitle: String {
        switch request {
        case .enableBiometrics: "Введите мастер-пароль"
        case .importBackup: "Пароль от резервной копии"
        case .changePassword: "Новый мастер-пароль"
        }
    }

    private func ask(_ newRequest: PasswordRequest) {
        request = newRequest
        passwordInput = ""
        passwordRepeat = ""
        showPasswordRequest = true
    }

    private func handlePassword() async {
        let password = passwordInput
        do {
            switch request {
            case .enableBiometrics:
                guard await vault.isCorrect(password) else { throw VaultError.wrongPassword }
                biometricsOn = BiometricUnlock.enable(password: password)

            case .importBackup:
                guard let file = importedFile else { return }
                try await vault.importBackup(file, password: password)
                importedFile = nil
                settings = vault.data.settings
                BiometricUnlock.disable()   // у копии может быть другой пароль
                biometricsOn = false
                alertText = "Резервная копия восстановлена"

            case .changePassword:
                guard password.count >= 8 else { alertText = "Минимум 8 символов"; return }
                guard password == passwordRepeat else { alertText = "Пароли не совпадают"; return }
                try await vault.changePassword(to: password)
                BiometricUnlock.disable()
                biometricsOn = false
                alertText = "Пароль изменён"
            }
        } catch {
            alertText = error.localizedDescription
        }
    }
}
