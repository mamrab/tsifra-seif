import Foundation

enum VaultItemType: String, Codable, CaseIterable, Identifiable {
    case password, cryptoWallet, secureNote, paymentCard, serverKey

    var id: String { rawValue }

    var title: String {
        switch self {
        case .password: "Пароль"
        case .cryptoWallet: "Криптокошелёк"
        case .secureNote: "Заметка"
        case .paymentCard: "Карта"
        case .serverKey: "Ключ API"
        }
    }

    var icon: String {
        switch self {
        case .password: "key.fill"
        case .cryptoWallet: "wallet.pass.fill"
        case .secureNote: "note.text"
        case .paymentCard: "creditcard.fill"
        case .serverKey: "server.rack"
        }
    }

    /// У этих типов есть логин и секрет (пароль, PIN карты, API-ключ)
    var hasLogin: Bool {
        self == .password || self == .paymentCard || self == .serverKey
    }

    /// Подписи полей «логин» и «секрет» для этого типа
    var fieldNames: (login: String, secret: String) {
        switch self {
        case .paymentCard: ("Номер карты", "PIN / CVV")
        case .serverKey: ("Сервер или сервис", "Ключ")
        default: ("Логин или email", "Пароль")
        }
    }
}

struct CryptoWalletData: Codable, Hashable {
    var network = "Ethereum"
    var address: String?
    var words: [String] = []
    var privateKey: String?
    var passphrase: String?

    /// Старые версии хранили пустые ячейки — их не считаем
    var filledWords: [String] { words.filter { !$0.isEmpty } }
}

struct VaultItem: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    var title = ""
    var itemType = VaultItemType.password
    var username: String?
    var password: String?
    var url: String?
    var notes: String?
    var favorite = false
    var cryptoData: CryptoWalletData?
    var createdAt = Date()
    var updatedAt = Date()
}

struct VaultSettings: Codable, Equatable {
    /// Через сколько минут в фоне закрывать сейф (0 — сразу)
    var autoLockMinutes = 0
    /// Через сколько секунд стирать скопированное из буфера обмена
    var clipboardClearSeconds = 30
}

/// Всё, что лежит внутри зашифрованного файла
struct VaultData: Codable {
    var items: [VaultItem] = []
    var settings = VaultSettings()
}

extension VaultItem {
    /// В списке и в его озвучивании нет текста заметки или полного номера карты.
    var subtitle: String {
        switch itemType {
        case .cryptoWallet:
            return cryptoData?.network.nonBlank ?? itemType.title
        case .paymentCard:
            let digits = (username ?? "").filter(\.isNumber)
            return digits.count >= 4 ? "•••• \(digits.suffix(4))" : itemType.title
        case .secureNote:
            return "Защищённая заметка"
        default:
            return username?.nonBlank ?? itemType.title
        }
    }

    /// Что копировать быстрым действием: пароль, seed-фраза или приватный ключ
    var secret: String? {
        var value = password
        if itemType == .cryptoWallet, let wallet = cryptoData {
            value = wallet.filledWords.isEmpty ? wallet.privateKey : wallet.filledWords.joined(separator: " ")
        }
        return value?.isEmpty == false ? value : nil
    }

    var secretTitle: String {
        guard itemType == .cryptoWallet else { return itemType.fieldNames.secret }
        return cryptoData?.filledWords.isEmpty == false ? "Seed-фраза" : "Приватный ключ"
    }

    /// Подсказки о незаполненных или слабых полях
    var problems: [String] {
        var list: [String] = []
        if itemType == .cryptoWallet {
            let wordCount = cryptoData?.filledWords.count ?? 0
            let hasKey = !(cryptoData?.privateKey ?? "").isEmpty
            if wordCount == 0 && !hasKey {
                list.append("Нет ни seed-фразы, ни приватного ключа")
            }
            if wordCount > 0 && ![12, 15, 18, 21, 24].contains(wordCount) {
                list.append("Проверьте длину seed-фразы. Обычно в ней 12, 15, 18, 21 или 24 слова.")
            }
        }
        if itemType.hasLogin {
            let length = password?.count ?? 0
            if length == 0 {
                list.append("Пустое поле «\(itemType.fieldNames.secret)»")
            } else if itemType == .password && length < 12 {
                list.append("Пароль короче 12 символов")
            }
        }
        return list
    }
}

private extension String {
    var nonBlank: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}

/// Вкладка, тип записи и строка поиска работают вместе.
struct VaultFilter: Equatable {
    enum Scope: String, CaseIterable {
        case all = "Все"
        case favorites = "Избранное"
        case review = "Проверка"
    }

    var scope = Scope.all
    var type: VaultItemType?
    var query = ""

    var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    func apply(to items: [VaultItem]) -> [VaultItem] {
        let text = searchText
        return items.filter { item in
            if let type, type != item.itemType { return false }
            if scope == .favorites && !item.favorite { return false }
            if scope == .review && item.problems.isEmpty { return false }
            if text.isEmpty { return true }
            return item.title.localizedCaseInsensitiveContains(text)
                || item.subtitle.localizedCaseInsensitiveContains(text)
                || (item.url ?? "").localizedCaseInsensitiveContains(text)
                || (item.itemType == .secureNote && item.notes?.localizedCaseInsensitiveContains(text) == true)
        }
    }
}
