import SwiftUI

struct ItemDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @ObservedObject var vault: CryptoVaultService

    private let isNew: Bool
    private let initial: VaultItem
    private let onCreate: (() -> Void)?
    @State private var draft: VaultItem
    @State private var wallet: CryptoWalletData
    @State private var seedText: String
    @State private var showSeed = false
    @State private var showGenerator = false
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var alertText: String?

    init(vault: CryptoVaultService, item: VaultItem?, initialType: VaultItemType = .password,
         favorite: Bool = false, onCreate: (() -> Void)? = nil) {
        self.vault = vault
        self.onCreate = onCreate
        isNew = item == nil
        let initial = item ?? VaultItem(itemType: initialType, favorite: favorite)
        self.initial = initial
        let wallet = initial.cryptoData ?? CryptoWalletData()
        _draft = State(initialValue: initial)
        _wallet = State(initialValue: wallet)
        _seedText = State(initialValue: wallet.filledWords.joined(separator: " "))
    }

    private var clipboardSeconds: Int { vault.data.settings.clipboardClearSeconds }

    private var hasChanges: Bool {
        draft != initial || wallet != (initial.cryptoData ?? CryptoWalletData())
            || seedText != (initial.cryptoData?.filledWords.joined(separator: " ") ?? "")
    }

    private var result: VaultItem {
        var item = draft
        item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !item.itemType.hasLogin {
            item.username = nil
            item.password = nil
            item.url = nil
        }
        if item.itemType == .cryptoWallet {
            var wallet = wallet
            if seedText != wallet.filledWords.joined(separator: " ") {
                wallet.words = seedText.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
            }
            item.cryptoData = wallet
        } else {
            item.cryptoData = nil
        }
        return item
    }

    var body: some View {
        NavigationStack {
            Form {
                identity
                if draft.itemType.hasLogin { loginSection }
                if draft.itemType == .cryptoWallet { walletSections }

                Section("Заметка") {
                    TextField("Текст заметки", text: $draft.notes.orEmpty, axis: .vertical)
                        .lineLimit(4...16)
                        .privacySensitive()
                        .accessibilityIdentifier("item.notes")
                }

                if !result.problems.isEmpty {
                    Section("Проверьте запись") {
                        ForEach(result.problems, id: \.self) { problem in
                            Label {
                                Text(problem).font(.callout)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                        }
                    }
                }

                if !isNew {
                    Section {
                        Button("Удалить запись", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Изменено \(initial.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
            }
            .navigationTitle(isNew ? "Новая запись" : "Запись")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        if hasChanges { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save)
                        .disabled(result.title.isEmpty)
                        .accessibilityIdentifier("item.save")
                }
            }
            .sheet(isPresented: $showGenerator) {
                GeneratorSheet(onUse: { draft.password = $0 })
            }
            .confirmationDialog("Удалить запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive, action: delete)
            }
            .confirmationDialog("Закрыть без сохранения?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Сбросить изменения", role: .destructive) { dismiss() }
                Button("Продолжить редактирование", role: .cancel) {}
            }
            .messageAlert($alertText)
        }
        .interactiveDismissDisabled(hasChanges)
        .onChange(of: phase) { _, phase in
            if phase != .active { showSeed = false }
        }
        .coveredWhenInactive()
    }

    private var identity: some View {
        Section {
            HStack(spacing: 10) {
                TypeIcon(type: draft.itemType)
                TextField("Название", text: $draft.title)
                    .font(.headline)
                    .accessibilityIdentifier("item.title")
                Button {
                    draft.favorite.toggle()
                } label: {
                    Image(systemName: draft.favorite ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(draft.favorite ? Color.orange : Color.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(draft.favorite ? "Убрать из избранного" : "Добавить в избранное")
                .accessibilityIdentifier("item.favorite")
            }
            Picker("Тип записи", selection: $draft.itemType) {
                ForEach(VaultItemType.allCases) { type in
                    Label(type.title, systemImage: type.icon).tag(type)
                }
            }
            .accessibilityIdentifier("item.type")
        } footer: {
            if !isNew && initial.itemType != draft.itemType {
                Text("При смене типа поля, которых нет в новой форме, будут удалены после сохранения.")
            }
        }
    }

    private var loginSection: some View {
        Section(draft.itemType == .paymentCard ? "Данные карты" : "Данные для входа") {
            TextField(draft.itemType.fieldNames.login, text: $draft.username.orEmpty)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(draft.itemType == .paymentCard ? .numberPad : .default)
                .privacySensitive()
                .accessibilityIdentifier("item.username")
            SecretField(title: draft.itemType.fieldNames.secret, text: $draft.password.orEmpty,
                        clipboardSeconds: clipboardSeconds)
            if draft.itemType == .password {
                Button("Сгенерировать пароль", systemImage: "dice") { showGenerator = true }
                    .accessibilityIdentifier("item.generate")
                TextField("Сайт", text: $draft.url.orEmpty)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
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
            HStack {
                Button(showSeed ? "Скрыть фразу" : "Показать или ввести", systemImage: showSeed ? "eye.slash" : "eye") {
                    showSeed.toggle()
                }
                .buttonStyle(.borderless)
                Spacer()
                CopySecretButton(title: "Seed-фраза", value: seedText, seconds: clipboardSeconds)
            }
            if showSeed {
                TextField("Слова через пробел", text: $seedText, axis: .vertical)
                    .font(.body.monospaced())
                    .lineLimit(4...12)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .privacySensitive()
            }
        } header: {
            Text("Seed-фраза")
        } footer: {
            Text("Количество слов — \(result.cryptoData?.filledWords.count ?? 0)")
        }

        Section("Ключи") {
            SecretField(title: "Приватный ключ", text: $wallet.privateKey.orEmpty, clipboardSeconds: clipboardSeconds)
            SecretField(title: "Дополнительная фраза", text: $wallet.passphrase.orEmpty, clipboardSeconds: clipboardSeconds)
        }
    }

    private func save() {
        do {
            try vault.save(result)
            if isNew { onCreate?() }
            dismiss()
        } catch { alertText = error.localizedDescription }
    }

    private func delete() {
        do {
            try vault.delete(id: draft.id)
            dismiss()
        } catch { alertText = error.localizedDescription }
    }
}
