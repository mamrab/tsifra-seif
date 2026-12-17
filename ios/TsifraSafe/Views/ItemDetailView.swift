import SwiftUI

/// Создание и редактирование записи. Правим копию (draft), в сейф пишем только по «Сохранить».
struct ItemDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var vault: CryptoVaultService

    private let isNew: Bool
    @State private var draft: VaultItem
    @State private var wallet: CryptoWalletData
    @State private var seedText: String
    @State private var showSeed: Bool
    @State private var showGenerator = false
    @State private var confirmDelete = false
    @State private var alertText: String?

    init(vault: CryptoVaultService, item: VaultItem?) {
        self.vault = vault
        isNew = item == nil
        let item = item ?? VaultItem()
        let wallet = item.cryptoData ?? CryptoWalletData()
        _draft = State(initialValue: item)
        _wallet = State(initialValue: wallet)
        _seedText = State(initialValue: wallet.filledWords.joined(separator: " "))
        _showSeed = State(initialValue: item.cryptoData == nil)
    }

    /// Итоговая запись: черновик + поля кошелька, лишние для типа поля очищены
    private var result: VaultItem {
        var item = draft
        item.title = item.title.trimmingCharacters(in: .whitespaces)
        if !item.itemType.hasLogin {
            item.username = nil
            item.password = nil
            item.url = nil
        }
        if item.itemType == .cryptoWallet {
            var wallet = wallet
            wallet.words = seedText.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
            item.cryptoData = wallet
        } else {
            item.cryptoData = nil
        }
        return item
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $draft.title)
                    Picker("Тип", selection: $draft.itemType) {
                        ForEach(VaultItemType.allCases) { type in
                            Label(type.title, systemImage: type.icon).tag(type)
                        }
                    }
                    Toggle("Избранное", isOn: $draft.favorite)
                }

                if draft.itemType.hasLogin {
                    loginSection
                }
                if draft.itemType == .cryptoWallet {
                    walletSections
                }

                Section("Заметка") {
                    TextEditor(text: $draft.notes.orEmpty)
                        .frame(minHeight: 80)
                }

                if !result.problems.isEmpty {
                    Section("Проверьте") {
                        ForEach(result.problems, id: \.self) { problem in
                            Label(problem, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    }
                }

                if !isNew {
                    Section {
                        Button("Удалить запись", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "Новая запись" : draft.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save)
                        .disabled(result.title.isEmpty)
                }
            }
            .sheet(isPresented: $showGenerator) {
                GeneratorSheet { draft.password = $0 }
            }
            .confirmationDialog("Удалить запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive, action: delete)
            }
            .messageAlert($alertText)
        }
    }

    private var loginSection: some View {
        Section("Данные для входа") {
            TextField(draft.itemType.fieldNames.login, text: $draft.username.orEmpty)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecretField(title: draft.itemType.fieldNames.secret, text: $draft.password.orEmpty,
                        clipboardSeconds: vault.data.settings.clipboardClearSeconds)
            Button("Сгенерировать пароль", systemImage: "dice") { showGenerator = true }
            if draft.itemType == .password {
                TextField("Сайт", text: $draft.url.orEmpty)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
            }
        }
    }

    @ViewBuilder
    private var walletSections: some View {
        Section("Кошелёк") {
            TextField("Сеть", text: $wallet.network)
            TextField("Публичный адрес", text: $wallet.address.orEmpty)
                .font(.body.monospaced())
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }

        Section {
            if showSeed {
                TextEditor(text: $seedText)
                    .font(.body.monospaced())
                    .frame(minHeight: 100)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } else {
                Button("Показать seed-фразу", systemImage: "eye") { showSeed = true }
            }
        } header: {
            Text("Seed-фраза")
        } footer: {
            Text("Слова через пробел. Сейчас: \(result.cryptoData?.words.count ?? 0)")
        }

        Section("Ключи") {
            SecretField(title: "Приватный ключ", text: $wallet.privateKey.orEmpty,
                        clipboardSeconds: vault.data.settings.clipboardClearSeconds)
            SecretField(title: "Дополнительная фраза", text: $wallet.passphrase.orEmpty,
                        clipboardSeconds: vault.data.settings.clipboardClearSeconds)
        }
    }

    private func save() {
        do {
            try vault.save(result)
            dismiss()
        } catch {
            alertText = error.localizedDescription
        }
    }

    private func delete() {
        do {
            try vault.delete(id: draft.id)
            dismiss()
        } catch {
            alertText = error.localizedDescription
        }
    }
}
