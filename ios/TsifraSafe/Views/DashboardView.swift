import SwiftUI

/// Главный экран: список записей с поиском и фильтром
struct DashboardView: View {
    @ObservedObject var vault: CryptoVaultService

    @State private var search = ""
    @State private var filter = Filter.all
    @State private var editing: VaultItem?
    @State private var isCreating = false
    @State private var showGenerator = false
    @State private var showSettings = false
    @State private var alertText: String?

    enum Filter: String, CaseIterable {
        case all = "Все", logins = "Пароли", crypto = "Крипто", notes = "Заметки", favorites = "★"

        func matches(_ item: VaultItem) -> Bool {
            switch self {
            case .all: true
            case .logins: item.itemType.hasLogin
            case .crypto: item.itemType == .cryptoWallet
            case .notes: item.itemType == .secureNote
            case .favorites: item.favorite
            }
        }
    }

    private var items: [VaultItem] {
        vault.data.items.filter { item in
            filter.matches(item) && (search.isEmpty
                || item.title.localizedCaseInsensitiveContains(search)
                || item.subtitle.localizedCaseInsensitiveContains(search)
                || (item.url ?? "").localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Фильтр", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                ForEach(items) { item in
                    row(item)
                }
            }
            .overlay {
                if items.isEmpty {
                    if search.isEmpty {
                        ContentUnavailableView("Записей нет", systemImage: "tray",
                                               description: Text("Нажмите +, чтобы добавить пароль, кошелёк или заметку"))
                    } else {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
            .navigationTitle("Сейф")
            .searchable(text: $search, prompt: "Поиск")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Настройки", systemImage: "gearshape") { showSettings = true }
                    Button("Заблокировать", systemImage: "lock") { vault.lock() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Генератор", systemImage: "dice") { showGenerator = true }
                    Button("Добавить", systemImage: "plus") { isCreating = true }
                }
            }
            .sheet(item: $editing) { item in
                ItemDetailView(vault: vault, item: item)
            }
            .sheet(isPresented: $isCreating) {
                ItemDetailView(vault: vault, item: nil)
            }
            .sheet(isPresented: $showGenerator) {
                GeneratorSheet(clipboardSeconds: vault.data.settings.clipboardClearSeconds)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(vault: vault)
            }
            .messageAlert($alertText)
        }
    }

    private func row(_ item: VaultItem) -> some View {
        Button {
            editing = item
        } label: {
            HStack(spacing: 12) {
                TypeIcon(type: item.itemType)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .foregroundStyle(.primary)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if !item.problems.isEmpty {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                if item.favorite {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                }
            }
        }
        .swipeActions(edge: .leading) {
            if let secret = item.secret {
                Button("Копировать", systemImage: "doc.on.doc") {
                    Clipboard.copy(secret, clearAfter: vault.data.settings.clipboardClearSeconds)
                }
                .tint(.blue)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Удалить", systemImage: "trash", role: .destructive) {
                do {
                    try vault.delete(id: item.id)
                } catch {
                    alertText = error.localizedDescription
                }
            }
        }
    }
}
