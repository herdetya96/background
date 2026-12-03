import Foundation

enum Fmt {
    static let locale = Locale(identifier: "id_ID")

    private static var cache: [String: DateFormatter] = [:]
    private static let lock = NSLock()

    /// Format tanggal pakai template (mis. "EEEE d MMMM") dengan locale Indonesia.
    static func date(_ date: Date, _ template: String, locale: Locale = Fmt.locale) -> String {
        lock.lock(); defer { lock.unlock() }
        let key = locale.identifier + "|" + template
        let formatter: DateFormatter
        if let cached = cache[key] {
            formatter = cached
        } else {
            formatter = DateFormatter()
            formatter.locale = locale
            formatter.setLocalizedDateFormatFromTemplate(template)
            cache[key] = formatter
        }
        return formatter.string(from: date)
    }

    /// Format tetap (tanpa diatur ulang oleh locale), mis. "d MMM yyyy" → "1 Dec 2026".
    static func fixed(_ date: Date, _ format: String, locale: Locale = Fmt.english) -> String {
        lock.lock(); defer { lock.unlock() }
        let key = "fixed|" + locale.identifier + "|" + format
        let formatter: DateFormatter
        if let cached = cache[key] {
            formatter = cached
        } else {
            formatter = DateFormatter()
            formatter.locale = locale
            formatter.dateFormat = format
            cache[key] = formatter
        }
        return formatter.string(from: date)
    }

    /// Bahasa Inggris — label widget desain Figma memakai "1 Dec 2026", "wed", "DEC".
    static let english = Locale(identifier: "en_US_POSIX")

    static func time(_ date: Date) -> String { Self.date(date, "HH:mm") }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    static func minutesText(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes >= 60 {
            return "\(minutes / 60)j \(minutes % 60)m"
        }
        return "\(minutes)m"
    }

    static func relativeDue(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Hari ini" }
        if cal.isDateInTomorrow(date) { return "Besok" }
        if cal.isDateInYesterday(date) { return "Kemarin" }
        return Self.date(date, "d MMM")
    }

    static func greeting(for date: Date = Date()) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 4..<11: return "Selamat pagi"
        case 11..<15: return "Selamat siang"
        case 15..<18: return "Selamat sore"
        default: return "Selamat malam"
        }
    }
}

extension Calendar {
    /// Kalender Gregorian dengan Senin sebagai hari pertama.
    static let deskboard: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Fmt.locale
        cal.firstWeekday = 2
        cal.timeZone = .current
        return cal
    }()
}
