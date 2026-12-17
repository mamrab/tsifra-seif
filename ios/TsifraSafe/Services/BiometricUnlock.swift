import Foundation
import LocalAuthentication
import Security

/// Вход по Face ID / Touch ID.
///
/// Мастер-пароль кладётся в Keychain с флагом .biometryCurrentSet:
/// iOS отдаёт его только после успешной биометрии, а если отпечатки или лица
/// в системе поменяли, запись перестаёт открываться.
enum BiometricUnlock {
    private static let service = "com.tsifra.seif.biometric"
    private static let enabledKey = "biometricUnlockEnabled" // флаг, не секрет

    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static var kind: (name: String, icon: String) {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return ("Face ID", "faceid")
        case .touchID: return ("Touch ID", "touchid")
        case .opticID: return ("Optic ID", "opticid")
        default: return ("Биометрия", "lock")
        }
    }

    @discardableResult
    static func enable(password: String) -> Bool {
        disable()
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil
        ) else { return false }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecValueData as String: Data(password.utf8),
            kSecAttrAccessControl as String: access,
        ]
        let saved = SecItemAdd(query as CFDictionary, nil) == errSecSuccess
        UserDefaults.standard.set(saved, forKey: enabledKey)
        return saved
    }

    static func disable() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: enabledKey)
    }

    /// Показывает системный запрос Face ID и возвращает пароль, либо nil при отмене
    static func readPassword() async -> String? {
        await Task.detached {
            let context = LAContext()
            context.localizedReason = "Открыть Цифра-Сейф"
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecReturnData as String: true,
                kSecUseAuthenticationContext as String: context,
            ]
            var result: AnyObject?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }.value
    }

    /// Первая версия хранила пароль в UserDefaults (base64) и в Keychain без биометрии. Стираем.
    static func removeLegacySecrets() {
        UserDefaults.standard.removeObject(forKey: "com.tsifra.seif.bio_token_v2")
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.tsifra.seif.master",
        ]
        SecItemDelete(query as CFDictionary)
    }
}
