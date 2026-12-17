import SwiftUI

struct LockView: View {
    @ObservedObject var vault: CryptoVaultService
    let autoUnlock: Bool

    private enum Field { case password, confirmation }
    @FocusState private var focus: Field?
    @Environment(\.scenePhase) private var phase
    @State private var password = ""
    @State private var confirmation = ""
    @State private var errorText: String?
    @State private var isBusy = false
    @State private var confirmReset = false

    private var isNew: Bool { !vault.exists }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        VaultMark()
                        Text("Цифра-Сейф")
                            .font(.largeTitle.bold())
                            .fontDesign(.rounded)
                            .accessibilityAddTraits(.isHeader)
                        Text(isNew ? "Создайте мастер-пароль для входа в сейф. Восстановить его нельзя." : "Введите мастер-пароль, чтобы открыть сейф.")
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)

                    credentials

                    VStack(spacing: 12) {
                        Button {
                            Task { await submit() }
                        } label: {
                            Group {
                                if isBusy {
                                    ProgressView().accessibilityLabel("Подождите")
                                } else {
                                    Label(isNew ? "Создать сейф" : "Открыть сейф",
                                          systemImage: isNew ? "lock.shield" : "lock.open.fill")
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .primaryVaultAction()
                        .controlSize(.large)
                        .disabled(isBusy || password.isEmpty || (isNew && confirmation.isEmpty))
                        .accessibilityIdentifier("vault.submit")

                        if !isNew && BiometricUnlock.isEnabled {
                            Button("Войти с \(BiometricUnlock.kind.name)", systemImage: BiometricUnlock.kind.icon) {
                                Task { await unlockWithBiometrics() }
                            }
                            .controlSize(.large)
                            .buttonStyle(.bordered)
                            .disabled(isBusy)
                        }
                    }

                    if isNew {
                        Label("Данные хранятся на этом iPhone", systemImage: "iphone")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Забыли пароль?") { confirmReset = true }
                            .font(.callout)
                            .frame(minHeight: 44)
                            .disabled(isBusy)
                    }
                }
                .frame(maxWidth: 420)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                RadialGradient(colors: [.cyan.opacity(0.16), .clear], center: .top, startRadius: 0, endRadius: 420)
            }
            .ignoresSafeArea()
        }
        .task {
            if autoUnlock && !isNew && BiometricUnlock.isEnabled { await unlockWithBiometrics() }
        }
        .confirmationDialog("Удалить сейф?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Удалить все записи", role: .destructive) {
                do {
                    try vault.reset()
                    password = ""
                    confirmation = ""
                    errorText = nil
                } catch { errorText = error.localizedDescription }
            }
        } message: {
            Text("Без мастер-пароля открыть сейф нельзя. Удаление сотрёт все записи на этом iPhone.")
        }
    }

    private var credentials: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "key").foregroundStyle(.secondary).accessibilityHidden(true)
                    SecureField("Мастер-пароль", text: $password)
                        .focused($focus, equals: .password)
                        .accessibilityIdentifier("vault.password")
                        .submitLabel(isNew ? .next : .go)
                        .onSubmit {
                            if isNew { focus = .confirmation } else { Task { await submit() } }
                        }
                }
                .frame(minHeight: 54)
                if isNew {
                    Divider()
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.shield").foregroundStyle(.secondary).accessibilityHidden(true)
                        SecureField("Повторите пароль", text: $confirmation)
                            .focused($focus, equals: .confirmation)
                            .accessibilityIdentifier("vault.confirmation")
                            .submitLabel(.go)
                            .onSubmit { Task { await submit() } }
                    }
                    .frame(minHeight: 54)
                }
            }
            .textContentType(isNew ? .newPassword : .password)
            .padding(.horizontal, 16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
            .disabled(isBusy)
            .onChange(of: password) { errorText = nil }
            .onChange(of: confirmation) { errorText = nil }

            if let errorText {
                Label(errorText, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if isNew {
                Label("Не менее 8 символов", systemImage: password.count >= 8 ? "checkmark.circle.fill" : "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func submit() async {
        guard !isBusy, !password.isEmpty else { return }
        errorText = nil
        if isNew {
            guard password.count >= 8 else { errorText = "Введите не менее 8 символов"; focus = .password; return }
            guard password == confirmation else { errorText = "Пароли не совпадают"; focus = .confirmation; return }
        }
        focus = nil
        isBusy = true
        defer { isBusy = false }
        do {
            if isNew { try await vault.create(password: password) }
            else { try await vault.unlock(password: password) }
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func unlockWithBiometrics() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        guard let saved = await BiometricUnlock.readPassword(), !Task.isCancelled, phase != .background else { return }
        do {
            try await vault.unlock(password: saved)
        } catch VaultError.wrongPassword {
            BiometricUnlock.disable()
            errorText = "Сохранённый пароль не подошёл. Войдите вручную."
        } catch {
            errorText = error.localizedDescription
        }
    }
}
