import SwiftUI

/// Экран входа. Если сейфа ещё нет, на нём же создаётся мастер-пароль.
struct LockView: View {
    @ObservedObject var vault: CryptoVaultService

    @State private var password = ""
    @State private var confirmation = ""
    @State private var errorText: String?
    @State private var isBusy = false
    @State private var confirmReset = false

    private var isNew: Bool { !vault.exists }

    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "lock.shield.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            Text("Цифра-Сейф")
                .font(.largeTitle.bold())

            Text(isNew ? "Придумайте мастер-пароль. Восстановить его нельзя." : "Введите мастер-пароль")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 0) {
                SecureField("Мастер-пароль", text: $password)
                    .padding(12)
                if isNew {
                    Divider()
                    SecureField("Повторите пароль", text: $confirmation)
                        .padding(12)
                }
            }
            .textContentType(isNew ? .newPassword : .password)
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
            .onSubmit { Task { await submit() } }

            if let errorText {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button {
                Task { await submit() }
            } label: {
                Group {
                    if isBusy {
                        ProgressView()
                    } else {
                        Text(isNew ? "Создать сейф" : "Открыть")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(password.isEmpty || isBusy)

            if !isNew && BiometricUnlock.isEnabled {
                Button(BiometricUnlock.kind.name, systemImage: BiometricUnlock.kind.icon) {
                    Task { await unlockWithBiometrics() }
                }
            }

            Spacer()

            if !isNew {
                Button("Забыли пароль?") { confirmReset = true }
                    .font(.footnote)
            }
        }
        .padding(24)
        .task {
            if !isNew && BiometricUnlock.isEnabled {
                await unlockWithBiometrics()
            }
        }
        .confirmationDialog("Удалить сейф?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Удалить все записи", role: .destructive) {
                vault.reset()
                password = ""
            }
        } message: {
            Text("Без мастер-пароля данные не расшифровать. Можно только удалить сейф и создать новый.")
        }
    }

    private func submit() async {
        guard !isBusy, !password.isEmpty else { return }
        errorText = nil

        if isNew {
            guard password.count >= 8 else { errorText = "Минимум 8 символов"; return }
            guard password == confirmation else { errorText = "Пароли не совпадают"; return }
        }

        isBusy = true
        defer { isBusy = false }
        do {
            if isNew {
                try await vault.create(password: password)
            } else {
                try await vault.unlock(password: password)
            }
        } catch {
            errorText = error.localizedDescription
            password = ""
        }
    }

    private func unlockWithBiometrics() async {
        guard let saved = await BiometricUnlock.readPassword() else { return }
        do {
            try await vault.unlock(password: saved)
        } catch {
            BiometricUnlock.disable()
            errorText = "Сохранённый пароль не подошёл. Войдите вручную."
        }
    }
}
