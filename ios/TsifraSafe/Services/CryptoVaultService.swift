import Foundation
import CryptoKit
import CommonCrypto

enum VaultError: LocalizedError {
    case wrongPassword, corruptedFile, locked

    var errorDescription: String? {
        switch self {
        case .wrongPassword: "Неверный мастер-пароль"
        case .corruptedFile: "Файл повреждён или это не файл сейфа"
        case .locked: "Сейф заблокирован"
        }
    }
}

/// Сейф хранится в одном зашифрованном файле vault.enc.
///
/// Формат файла: "TSF2" (4 байта) + соль (16 байт) + AES-GCM (nonce + шифротекст + тег).
/// Ключ = PBKDF2-SHA256(мастер-пароль, соль, 600 000 раундов). Пароля в файле нет.
@MainActor
final class CryptoVaultService: ObservableObject {
    @Published private(set) var exists = false
    @Published private(set) var isUnlocked = false
    @Published private(set) var data = VaultData()

    let fileURL = URL.documentsDirectory.appending(path: "vault.enc")
    private var key: SymmetricKey?
    private var salt = Data()
    private var session = UUID()

    init() {
        exists = FileManager.default.fileExists(atPath: fileURL.path)
        BiometricUnlock.removeLegacySecrets()
    }

    // MARK: - Открыть и закрыть

    func create(password: String) async throws {
        let current = session
        let salt = Self.randomSalt()
        let key = await Self.deriveKey(password, salt)
        guard current == session, !exists else { throw VaultError.locked }
        try write(VaultData(), key: key, salt: salt)
        self.key = key
        self.salt = salt
        data = VaultData()
        exists = true
        isUnlocked = true
    }

    func unlock(password: String) async throws {
        try await open(Data(contentsOf: fileURL), password: password)
    }

    /// Восстановление из резервной копии: файл заменяется, только если к нему подошёл пароль
    func importBackup(_ file: Data, password: String) async throws {
        guard isUnlocked else { throw VaultError.locked }
        try await open(file, password: password, saveToDisk: true)
    }

    func lock() {
        session = UUID()
        key = nil
        data = VaultData()
        isUnlocked = false
    }

    func reset() throws {
        try FileManager.default.removeItem(at: fileURL)
        BiometricUnlock.disable()
        lock()
        exists = false
    }

    private func open(_ file: Data, password: String, saveToDisk: Bool = false) async throws {
        let current = session
        guard file.count > 20 else { throw VaultError.corruptedFile }
        let format = String(decoding: file.prefix(4), as: UTF8.self)
        var salt = Data(file.dropFirst(4).prefix(16))
        let sealed = Data(file.dropFirst(20))

        var key: SymmetricKey
        switch format {
        case "TSF2": key = await Self.deriveKey(password, salt)
        case "TSRF": key = Self.legacyKey(password, salt)
        default: throw VaultError.corruptedFile
        }

        guard let box = try? AES.GCM.SealedBox(combined: sealed),
              let json = try? AES.GCM.open(box, using: key) else {
            throw VaultError.wrongPassword
        }
        guard let loaded = try? JSONDecoder().decode(VaultData.self, from: json) else {
            throw VaultError.corruptedFile
        }

        // Файл первой версии (слабый ключ через HKDF) сразу перешифровываем через PBKDF2
        if format == "TSRF" {
            salt = Self.randomSalt()
            key = await Self.deriveKey(password, salt)
        }
        guard current == session else { throw VaultError.locked }
        if format == "TSRF" || saveToDisk {
            try write(loaded, key: key, salt: salt)
        }

        self.key = key
        self.salt = salt
        data = loaded
        exists = true
        isUnlocked = true
    }

    // MARK: - Изменить данные

    func save(_ item: VaultItem) throws {
        var item = item
        item.updatedAt = Date()
        try commit { data in
            if let index = data.items.firstIndex(where: { $0.id == item.id }) {
                data.items[index] = item
            } else {
                data.items.insert(item, at: 0)
            }
        }
    }

    func delete(id: String) throws {
        try commit { data in data.items.removeAll { $0.id == id } }
    }

    func updateSettings(_ settings: VaultSettings) throws {
        try commit { data in data.settings = settings }
    }

    func changePassword(to password: String) async throws {
        guard isUnlocked else { throw VaultError.locked }
        let current = session
        let salt = Self.randomSalt()
        let key = await Self.deriveKey(password, salt)
        guard current == session, isUnlocked else { throw VaultError.locked }
        try write(data, key: key, salt: salt)
        self.key = key
        self.salt = salt
    }

    /// Проверяет пароль, не трогая файл (нужно для включения Face ID)
    func isCorrect(_ password: String) async -> Bool {
        guard let key else { return false }
        let current = session
        let candidate = await Self.deriveKey(password, salt)
        guard current == session else { return false }
        return candidate.withUnsafeBytes { Data($0) } == key.withUnsafeBytes { Data($0) }
    }

    /// Меняет копию данных, пишет её на диск и только после успешной записи обновляет экран
    private func commit(_ change: (inout VaultData) -> Void) throws {
        guard let key else { throw VaultError.locked }
        var updated = data
        change(&updated)
        try write(updated, key: key, salt: salt)
        data = updated
    }

    private func write(_ data: VaultData, key: SymmetricKey, salt: Data) throws {
        let json = try JSONEncoder().encode(data)
        guard let sealed = try AES.GCM.seal(json, using: key).combined else {
            throw VaultError.corruptedFile
        }
        let file = Data("TSF2".utf8) + salt + sealed
        try file.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    // MARK: - Криптография

    /// PBKDF2: 600 000 раундов SHA-256, поэтому каждая попытка подобрать пароль стоит дорого.
    /// Функция nonisolated async, поэтому считается в фоне и не замораживает интерфейс.
    private nonisolated static func deriveKey(_ password: String, _ salt: Data) async -> SymmetricKey {
        var key = [UInt8](repeating: 0, count: 32)
        let saltBytes = [UInt8](salt)
        CCKeyDerivationPBKDF(
            CCPBKDFAlgorithm(kCCPBKDF2),
            password, password.utf8.count,
            saltBytes, saltBytes.count,
            CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
            &key, 32
        )
        return SymmetricKey(data: key)
    }

    /// Ключ первой версии приложения. Нужен только чтобы открыть старый файл
    private nonisolated static func legacyKey(_ password: String, _ salt: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: Data(password.utf8)),
            salt: salt,
            info: Data("TsifraSafe-V1-MasterKey".utf8),
            outputByteCount: 32
        )
    }

    private nonisolated static func randomSalt() -> Data {
        Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    }
}
