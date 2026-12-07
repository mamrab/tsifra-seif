import Foundation

/// Генератор паролей. randomElement() берёт системный криптостойкий генератор случайных чисел.
enum PasswordGenerator {
    struct Options: Equatable {
        var length = 20
        var uppercase = true
        var lowercase = true
        var digits = true
        var symbols = true
    }

    /// Наборы символов. Похожие буквы (I, l, O) убраны, чтобы пароль было легко переписать
    static func charsets(_ options: Options) -> [String] {
        var sets: [String] = []
        if options.uppercase { sets.append("ABCDEFGHJKLMNPQRSTUVWXYZ") }
        if options.lowercase { sets.append("abcdefghijkmnopqrstuvwxyz") }
        if options.digits { sets.append("0123456789") }
        if options.symbols { sets.append("!@#$%^&*-_=+?") }
        return sets.isEmpty ? ["abcdefghijkmnopqrstuvwxyz"] : sets
    }

    static func generate(_ options: Options) -> String {
        let sets = charsets(options)
        let all = sets.joined()
        // По одному символу из каждого набора, остальное из общего пула, потом перемешиваем
        var chars = sets.map { $0.randomElement()! }
        while chars.count < options.length {
            chars.append(all.randomElement()!)
        }
        return String(chars.shuffled())
    }

    /// Стойкость в битах: длина × log2(размер алфавита)
    static func bits(_ options: Options) -> Int {
        let alphabet = Double(charsets(options).joined().count)
        return Int(Double(options.length) * log2(alphabet))
    }

    static func label(bits: Int) -> String {
        switch bits {
        case ..<50: "Слабый"
        case ..<80: "Средний"
        case ..<100: "Хороший"
        default: "Отличный"
        }
    }
}
