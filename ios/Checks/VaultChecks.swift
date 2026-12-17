import Foundation

/// Runs without a simulator. Fixtures are in memory and never touch the user's vault.
@main
struct VaultChecks {
    static func main() throws {
        let login = VaultItem(title: "Почта", username: "test@example.org", password: "example-short",
                              url: "https://example.org", favorite: true)
        let short = VaultItem(title: "Библиотека", password: "short")
        let card = VaultItem(title: "Карта", itemType: .paymentCard, username: "0000 0000 0000 1234", password: "000")
        let note = VaultItem(title: "Заметка", itemType: .secureNote, notes: "Учебный пример")
        let api = VaultItem(title: "Сервис", itemType: .serverKey, favorite: true)
        let crypto = VaultItem(title: "Кошелёк", itemType: .cryptoWallet,
                               cryptoData: CryptoWalletData(words: ["a", "", "b"]))
        let items = [login, short, card, note, api, crypto]
        precondition(VaultFilter().apply(to: items) == items)
        precondition(VaultFilter(scope: .favorites).apply(to: items) == [login, api])
        precondition(VaultFilter(scope: .review).apply(to: items) == [short, api, crypto])
        precondition(VaultFilter(scope: .favorites, type: .password, query: " ПОЧТА ").apply(to: items) == [login])
        precondition(VaultFilter(query: "example.org").apply(to: items) == [login])
        precondition(VaultFilter(query: "Учебный").apply(to: items) == [note])
        precondition(VaultFilter(query: "example-short").apply(to: items).isEmpty)
        precondition(VaultFilter(query: "1234").apply(to: items) == [card])
        precondition(!note.subtitle.contains("Учебный") && card.subtitle == "•••• 1234")
        precondition(crypto.secret == "a b" && crypto.problems.count == 1)
        for type in VaultItemType.allCases {
            precondition(VaultFilter(type: type).apply(to: items) == items.filter { $0.itemType == type })
        }
        let data = try JSONEncoder().encode(VaultData(items: items))
        let decoded = try JSONDecoder().decode(VaultData.self, from: data)
        precondition(decoded.items.map(\.id) == items.map(\.id))
        precondition(decoded.settings == VaultSettings())
        print("Vault checks passed: 5 types, scopes, search, preview privacy, JSON round-trip")

        var checked = 0
        for mask in 1...15 {
            for length in 4...64 {
                let options = PasswordGenerator.Options(length: length, uppercase: mask & 1 != 0,
                                                       lowercase: mask & 2 != 0, digits: mask & 4 != 0,
                                                       symbols: mask & 8 != 0)
                let value = PasswordGenerator.generate(options)
                let sets = PasswordGenerator.charsets(options)
                precondition(value.count == length)
                precondition(Set(value).isSubset(of: Set(sets.joined())))
                precondition(sets.allSatisfy { !Set($0).isDisjoint(with: Set(value)) })
                checked += 1
            }
        }
        print("Generator checks passed: \(checked) combinations")
    }
}
