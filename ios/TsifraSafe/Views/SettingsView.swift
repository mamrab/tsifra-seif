import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var vault: CryptoVaultService
    @State private var biometricsOn = BiometricUnlock.isEnabled
    @State private var showImporter = false
    @State private var importedFile: Data?
    @State private var confirmReset = false
    @State private var alertText: String?
    @State private var isProcessing = false

    enum PasswordRequest { case enableBiometrics, importBackup, changePassword }
    @State private var request = PasswordRequest.enableBiometrics
    @State private var showPasswordRequest = false
    @State private var passwordInput = ""
    @State private var passwordRepeat = ""

    var body: some View {
        NavigationStack {
            Form {
                access
                timers
                backup
                Section {
                    Button("Удалить сейф", systemImage: "trash", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Удаление сотрёт все записи на этом iPhone. Сохраните копию, если они ещё понадобятся.")
                }
            }
            .disabled(isProcessing)
            .overlay {
                if isProcessing { ProgressView("Обработка…").padding().background(.regularMaterial, in: .rect(cornerRadius: 16)) }
            }
            .navigationTitle("Настройки")
            .lockAction(vault.lock)
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
                do {
                    let url = try result.get()
                    let hasAccess = url.startAccessingSecurityScopedResource()
                    defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                    importedFile = try Data(contentsOf: url)
                    ask(.importBackup)
                } catch { alertText = error.localizedDescription }
            }
            .alert(requestTitle, isPresented: $showPasswordRequest) {
                SecureField(request == .changePassword ? "Новый пароль" : "Пароль", text: $passwordInput)
                if request == .changePassword {
                    SecureField("Повторите пароль", text: $passwordRepeat)
                }
                Button("Отмена", role: .cancel, action: clearRequest)
                Button(request == .importBackup ? "Заменить записи" : "Подтвердить",
                       role: request == .importBackup ? .destructive : nil) {
                    Task { await handlePassword() }
                }
            } message: {
                switch request {
                case .enableBiometrics:
                    Text("Мастер-пароль будет сохранён в связке ключей этого iPhone для входа по биометрии.")
                case .importBackup:
                    Text("После проверки пароля копия заменит все записи и настройки сейфа.")
                case .changePassword:
                    Text("Используйте не менее 8 символов. Старые копии по-прежнему открываются прежним паролем.")
                }
            }
            .confirmationDialog("Удалить сейф?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Удалить все записи", role: .destructive) {
                    do { try vault.reset() } catch { alertText = error.localizedDescription }
                }
            } message: {
                Text("Это действие нельзя отменить.")
            }
            .messageAlert($alertText)
        }
    }

    private var access: some View {
        Section("Вход в сейф") {
            if BiometricUnlock.isAvailable || biometricsOn {
                Toggle(isOn: Binding(
                    get: { biometricsOn },
                    set: { on in
                        if on { ask(.enableBiometrics) }
                        else {
                            BiometricUnlock.disable()
                            biometricsOn = false
                        }
                    }
                )) {
                    Label(BiometricUnlock.kind.name, systemImage: BiometricUnlock.kind.icon)
                }
            }
            Button("Сменить мастер-пароль", systemImage: "key") { ask(.changePassword) }
        }
    }

    private var timers: some View {
        Section {
            Picker(selection: setting(\.autoLockMinutes)) {
                Text("Сразу").tag(0)
                Text("1 мин").tag(1)
                Text("5 мин").tag(5)
                Text("15 мин").tag(15)
            } label: {
                Label("Автоблокировка", systemImage: "lock.rotation")
            }
            Picker(selection: setting(\.clipboardClearSeconds)) {
                Text("30 с").tag(30)
                Text("1 мин").tag(60)
                Text("2 мин").tag(120)
            } label: {
                Label("Очистка буфера", systemImage: "clipboard")
            }
        } header: {
            Text("Приватность")
        } footer: {
            Text("Отсчёт до блокировки начинается при сворачивании приложения. Скопированные секреты доступны только на этом iPhone.")
        }
    }

    private var backup: some View {
        Section {
            ShareLink(item: vault.fileURL) {
                Label("Сохранить копию", systemImage: "square.and.arrow.up")
            }
            Button("Восстановить из файла", systemImage: "square.and.arrow.down") {
                showImporter = true
            }
        } header: {
            Text("Резервная копия")
        } footer: {
            Text("Копия зашифрована. Для восстановления нужен мастер-пароль, действовавший при её создании.")
        }
    }

    private func setting(_ path: WritableKeyPath<VaultSettings, Int>) -> Binding<Int> {
        Binding(
            get: { vault.data.settings[keyPath: path] },
            set: { value in
                var settings = vault.data.settings
                settings[keyPath: path] = value
                do { try vault.updateSettings(settings) }
                catch { alertText = error.localizedDescription }
            }
        )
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

    private func clearRequest() {
        passwordInput = ""
        passwordRepeat = ""
        importedFile = nil
    }

    private func handlePassword() async {
        guard !isProcessing else { return }
        isProcessing = true
        defer { clearRequest(); isProcessing = false }
        let password = passwordInput
        do {
            switch request {
            case .enableBiometrics:
                guard await vault.isCorrect(password) else { throw VaultError.wrongPassword }
                biometricsOn = BiometricUnlock.enable(password: password)
                if !biometricsOn { alertText = "Не удалось включить вход по биометрии" }
            case .importBackup:
                guard let file = importedFile else { return }
                try await vault.importBackup(file, password: password)
                BiometricUnlock.disable()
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
        } catch { alertText = error.localizedDescription }
    }
}
