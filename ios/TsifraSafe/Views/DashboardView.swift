import SwiftUI

struct DashboardView: View {
    @ObservedObject var vault: CryptoVaultService

    var body: some View {
        TabView {
            VaultList(vault: vault)
                .tabItem { Label("Сейф", systemImage: "lock.shield.fill") }

            GeneratorSheet(clipboardSeconds: vault.data.settings.clipboardClearSeconds, lock: vault.lock)
                .tabItem { Label("Генератор", systemImage: "dice.fill") }

            SettingsView(vault: vault)
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
        }
    }
}

private struct VaultList: View {
    @ObservedObject var vault: CryptoVaultService
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = VaultFilter()
    @State private var editing: VaultItem?
    @State private var isCreating = false
    @State private var pendingDelete: VaultItem?
    @State private var copiedID: String?
    @State private var alertText: String?

    var body: some View {
        NavigationStack {
            Group {
                if vault.data.items.isEmpty {
                    ContentUnavailableView {
                        Label("Сейф пуст", systemImage: "lock.open")
                    } description: {
                        Text("Добавьте пароль, карту, заметку, ключ API или криптокошелёк.")
                    } actions: {
                        Button("Добавить запись", systemImage: "plus") { isCreating = true }
                            .primaryVaultAction()
                            .controlSize(.large)
                            .accessibilityIdentifier("vault.firstItem")
                    }
                } else {
                    entries
                }
            }
            .navigationTitle("Сейф")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Добавить запись", systemImage: "plus") { isCreating = true }
                        .accessibilityIdentifier("vault.add")
                }
            }
            .lockAction(vault.lock)
            .sheet(item: $editing) { item in
                ItemDetailView(vault: vault, item: item)
            }
            .sheet(isPresented: $isCreating) {
                ItemDetailView(vault: vault, item: nil, initialType: filter.type ?? .password,
                               favorite: filter.scope == .favorites) {
                    filter = VaultFilter()
                }
            }
            .confirmationDialog("Удалить запись?", isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ), titleVisibility: .visible, presenting: pendingDelete) { item in
                Button("Удалить", role: .destructive) {
                    do { try vault.delete(id: item.id) }
                    catch { alertText = error.localizedDescription }
                }
            } message: { item in
                Text("Запись «\(item.title)» будет удалена из сейфа.")
            }
            .onChange(of: vault.data.items.isEmpty) { _, empty in
                if empty { filter = VaultFilter() }
            }
            .messageAlert($alertText)
        }
    }

    private var entries: some View {
        let items = filter.apply(to: vault.data.items)
        return List {
            scopeSelector
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            Section {
                if items.isEmpty {
                    emptyResults
                        .listRowBackground(Color.clear)
                }
                ForEach(items) { item in
                    row(item)
                }
            } header: {
                HStack {
                    typePicker
                    Spacer()
                    Text("\(items.count)")
                        .monospacedDigit()
                        .accessibilityLabel("Записей в списке \(items.count)")
                }
                .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $filter.query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Поиск по сейфу")
        .scrollDismissesKeyboard(.interactively)
        .task(id: copiedID) {
            guard copiedID != nil else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copiedID = nil
        }
    }

    @ViewBuilder
    private var scopeSelector: some View {
        let picker = Picker("Раздел", selection: $filter.scope) {
            ForEach(VaultFilter.Scope.allCases, id: \.self) { scope in
                Text(scope.rawValue).tag(scope)
            }
        }
        if typeSize >= .xxLarge {
            picker.pickerStyle(.menu)
        } else {
            #if compiler(>=6.4)
            if #available(iOS 27.0, *) {
                picker.pickerStyle(.tabs)
            } else {
                picker.pickerStyle(.segmented)
            }
            #else
            picker.pickerStyle(.segmented)
            #endif
        }
    }

    private var typePicker: some View {
        Menu {
            Picker("Тип записи", selection: $filter.type) {
                Text("Все типы").tag(nil as VaultItemType?)
                ForEach(VaultItemType.allCases) { type in
                    Label(type.title, systemImage: type.icon).tag(Optional(type))
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(filter.type?.title ?? "Все типы")
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Тип записи")
        .accessibilityValue(filter.type?.title ?? "Все типы")
    }

    @ViewBuilder
    private var emptyResults: some View {
        if !filter.searchText.isEmpty || filter.type != nil {
            ContentUnavailableView {
                Label("Ничего не найдено", systemImage: "magnifyingglass")
            } description: {
                Text("Попробуйте другой запрос или измените фильтр.")
            } actions: {
                Button("Сбросить фильтры") { filter = VaultFilter() }
            }
        } else if filter.scope == .favorites {
            ContentUnavailableView("Нет избранных записей", systemImage: "star",
                                   description: Text("Откройте запись и нажмите на звезду."))
        } else {
            ContentUnavailableView("Нет замечаний", systemImage: "checkmark.circle",
                                   description: Text("Здесь появятся записи с коротким паролем, пустым секретом или необычной длиной seed-фразы."))
        }
    }

    private func row(_ item: VaultItem) -> some View {
        Button {
            editing = item
        } label: {
            HStack(spacing: 12) {
                TypeIcon(type: item.itemType)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(.headline).lineLimit(2)
                    Text(copiedID == item.id ? "Скопировано" : item.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if filter.scope == .review, let problem = item.problems.first {
                        Text(problem).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                if item.favorite {
                    Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel("Избранное")
                }
                if !item.problems.isEmpty {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Требуется проверка")
                }
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Открыть запись")
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if let value = item.secret {
                Button("Копировать", systemImage: "doc.on.doc") {
                    Clipboard.copy(value, clearAfter: vault.data.settings.clipboardClearSeconds)
                    copiedID = item.id
                }
                .tint(.blue)
            }
            Button(item.favorite ? "Убрать из избранного" : "В избранное",
                   systemImage: item.favorite ? "star.slash" : "star") {
                var updated = item
                updated.favorite.toggle()
                do { try vault.save(updated) }
                catch { alertText = error.localizedDescription }
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Удалить", systemImage: "trash", role: .destructive) {
                pendingDelete = item
            }
        }
    }
}
