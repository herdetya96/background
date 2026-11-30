import Foundation
import GoogleSignIn
import AppKit
import SwiftUI
import WidgetKit

struct GoogleCalendarInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let colorHex: String?
    let isPrimary: Bool
    let isSelected: Bool
    let canWrite: Bool
}

enum GoogleCalendarError: LocalizedError {
    case notConfigured
    case notSignedIn
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Google Client ID belum diisi di Config/Deskboard.xcconfig."
        case .notSignedIn: return "Belum masuk ke akun Google."
        case let .http(code, message): return "Google Calendar error \(code): \(message)"
        }
    }
}

/// Integrasi Google Calendar via Google Sign-In + Calendar REST API v3.
@MainActor
final class GoogleCalendarService: ObservableObject {
    static let shared = GoogleCalendarService()

    static let scopes = [
        "https://www.googleapis.com/auth/calendar.readonly",
        "https://www.googleapis.com/auth/calendar.events"
    ]

    @Published private(set) var user: GIDGoogleUser?
    @Published private(set) var calendars: [GoogleCalendarInfo] = []
    @Published private(set) var upcomingEvents: [CalendarEvent] = EventCache.load()
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let baseURL = URL(string: "https://www.googleapis.com/calendar/v3")!

    private init() {}

    var isConfigured: Bool {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
              id.hasSuffix(".apps.googleusercontent.com") else { return false }
        // Sign-In juga butuh URL scheme reversed client ID, kalau tidak SDK akan crash saat login.
        let schemes = (Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? [])
            .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return schemes.contains { $0.hasPrefix("com.googleusercontent.apps.") }
    }

    var isSignedIn: Bool { user != nil }
    var email: String? { user?.profile?.email }
    var displayName: String? { user?.profile?.name }

    // MARK: Auth

    func restore() async {
        guard isConfigured, GIDSignIn.sharedInstance.hasPreviousSignIn() else { return }
        do {
            user = try await GIDSignIn.sharedInstance.restorePreviousSignIn()
            await refreshAll()
        } catch {
            user = nil
        }
    }

    func signIn() async {
        guard isConfigured else {
            errorMessage = GoogleCalendarError.notConfigured.errorDescription
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        guard let presenter = Self.presentingWindow() else {
            errorMessage = "Buka jendela utama Deskboard dulu, lalu coba masuk lagi."
            return
        }
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter,
                hint: nil,
                additionalScopes: Self.scopes
            )
            user = result.user
            await refreshAll()
        } catch {
            if (error as? GIDSignInError)?.code != .canceled {
                errorMessage = error.localizedDescription
            }
        }
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
        user = nil
        calendars = []
        upcomingEvents = []
        EventCache.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Fetching

    func refreshAll() async {
        await loadCalendars()
        await refreshUpcoming()
    }

    /// Event 14 hari ke depan — dipakai desktop & widget (di-cache ke App Group).
    func refreshUpcoming() async {
        guard isSignedIn else { return }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 14, to: start) ?? start
        if let events = try? await events(from: start, to: end) {
            upcomingEvents = events
            EventCache.save(events)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func loadCalendars() async {
        do {
            let data = try await request(path: "users/me/calendarList", query: [URLQueryItem(name: "minAccessRole", value: "reader")])
            let list = try JSONDecoder().decode(GCalCalendarList.self, from: data)
            calendars = (list.items ?? []).map {
                GoogleCalendarInfo(
                    id: $0.id,
                    name: $0.summaryOverride ?? $0.summary ?? "Kalender",
                    colorHex: $0.backgroundColor,
                    isPrimary: $0.primary ?? false,
                    isSelected: $0.selected ?? ($0.primary ?? false),
                    canWrite: ["owner", "writer"].contains($0.accessRole ?? "")
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Ambil event dari semua kalender yang dicentang di Google Calendar.
    func events(from start: Date, to end: Date) async throws -> [CalendarEvent] {
        if calendars.isEmpty { await loadCalendars() }
        let targets = calendars.filter(\.isSelected)
        let list = targets.isEmpty
            ? [GoogleCalendarInfo(id: "primary", name: "Utama", colorHex: nil, isPrimary: true, isSelected: true, canWrite: true)]
            : targets

        isLoading = true
        defer { isLoading = false }

        var all: [CalendarEvent] = []
        try await withThrowingTaskGroup(of: [CalendarEvent].self) { group in
            for cal in list {
                group.addTask { try await self.fetchEvents(calendar: cal, from: start, to: end) }
            }
            for try await chunk in group { all.append(contentsOf: chunk) }
        }
        return all.sorted { $0.start < $1.start }
    }

    private func fetchEvents(calendar: GoogleCalendarInfo, from start: Date, to end: Date) async throws -> [CalendarEvent] {
        let iso = ISO8601DateFormatter()
        var result: [CalendarEvent] = []
        var pageToken: String?
        repeat {
            var query = [
                URLQueryItem(name: "timeMin", value: iso.string(from: start)),
                URLQueryItem(name: "timeMax", value: iso.string(from: end)),
                URLQueryItem(name: "singleEvents", value: "true"),
                URLQueryItem(name: "orderBy", value: "startTime"),
                URLQueryItem(name: "maxResults", value: "250")
            ]
            if let pageToken { query.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            let encodedID = calendar.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? calendar.id
            let data = try await request(path: "calendars/\(encodedID)/events", query: query)
            let page = try JSONDecoder().decode(GCalEventList.self, from: data)
            result += (page.items ?? []).compactMap { $0.toEvent(calendar: calendar) }
            pageToken = page.nextPageToken
        } while pageToken != nil
        return result
    }

    // MARK: Creating

    @discardableResult
    func createEvent(
        title: String,
        start: Date,
        end: Date,
        isAllDay: Bool,
        location: String?,
        notes: String?,
        calendarID: String = "primary"
    ) async throws -> String {
        var body: [String: Any] = ["summary": title]
        if let location, !location.isEmpty { body["location"] = location }
        if let notes, !notes.isEmpty { body["description"] = notes }

        if isAllDay {
            let dayFormatter = DateFormatter()
            dayFormatter.calendar = Calendar(identifier: .gregorian)
            dayFormatter.dateFormat = "yyyy-MM-dd"
            let startDay = Calendar.current.startOfDay(for: start)
            let endDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: max(end, start))) ?? startDay
            body["start"] = ["date": dayFormatter.string(from: startDay)]
            body["end"] = ["date": dayFormatter.string(from: endDay)]
        } else {
            let iso = ISO8601DateFormatter()
            let tz = TimeZone.current.identifier
            body["start"] = ["dateTime": iso.string(from: start), "timeZone": tz]
            body["end"] = ["dateTime": iso.string(from: max(end, start.addingTimeInterval(15 * 60))), "timeZone": tz]
        }

        let encodedID = calendarID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? calendarID
        let data = try await request(
            path: "calendars/\(encodedID)/events",
            method: "POST",
            body: try JSONSerialization.data(withJSONObject: body)
        )
        let created = try JSONDecoder().decode(GCalEvent.self, from: data)
        await refreshUpcoming()
        return created.id
    }

    func deleteEvent(_ event: CalendarEvent) async throws {
        let calID = event.calendarID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? event.calendarID
        _ = try await request(path: "calendars/\(calID)/events/\(event.id)", method: "DELETE")
        await refreshUpcoming()
    }

    // MARK: HTTP

    private func accessToken() async throws -> String {
        guard isConfigured else { throw GoogleCalendarError.notConfigured }
        guard let user else { throw GoogleCalendarError.notSignedIn }
        let refreshed = try await user.refreshTokensIfNeeded()
        self.user = refreshed
        return refreshed.accessToken.tokenString
    }

    private func request(
        path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        body: Data? = nil
    ) async throws -> Data {
        let token = try await accessToken()
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        // appendingPathComponent meng-encode ulang "%" — susun path secara manual.
        components.percentEncodedPath = baseURL.path + "/" + path
        if !query.isEmpty { components.queryItems = query }

        var req = URLRequest(url: components.url!)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(GCalErrorEnvelope.self, from: data))?.error.message
                ?? String(data: data, encoding: .utf8) ?? ""
            throw GoogleCalendarError.http(status, message)
        }
        return data
    }

    private static func presentingWindow() -> NSWindow? {
        if let key = NSApp.keyWindow, !(key is DesktopWindow) { return key }
        return NSApp.windows.first { $0.isVisible && $0.canBecomeKey && !($0 is DesktopWindow) }
    }
}

// MARK: - Google API DTOs

private struct GCalErrorEnvelope: Decodable {
    struct Body: Decodable { let message: String }
    let error: Body
}

private struct GCalCalendarList: Decodable {
    let items: [GCalCalendar]?
}

private struct GCalCalendar: Decodable {
    let id: String
    let summary: String?
    let summaryOverride: String?
    let backgroundColor: String?
    let primary: Bool?
    let selected: Bool?
    let accessRole: String?
}

private struct GCalEventList: Decodable {
    let items: [GCalEvent]?
    let nextPageToken: String?
}

private struct GCalDateTime: Decodable {
    let dateTime: String?
    let date: String?
}

private struct GCalEvent: Decodable {
    let id: String
    let status: String?
    let summary: String?
    let description: String?
    let location: String?
    let htmlLink: String?
    let start: GCalDateTime?
    let end: GCalDateTime?

    func toEvent(calendar: GoogleCalendarInfo) -> CalendarEvent? {
        guard status != "cancelled", let start, let end else { return nil }
        let isAllDay = start.dateTime == nil
        guard let startDate = Self.parse(start), let endDate = Self.parse(end) else { return nil }
        return CalendarEvent(
            id: id,
            calendarID: calendar.id,
            calendarName: calendar.name,
            title: summary?.isEmpty == false ? summary! : "(Tanpa judul)",
            start: startDate,
            end: endDate,
            isAllDay: isAllDay,
            location: location,
            notes: description,
            colorHex: calendar.colorHex,
            link: htmlLink
        )
    }

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let dayOnly: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func parse(_ value: GCalDateTime) -> Date? {
        if let dateTime = value.dateTime {
            return isoPlain.date(from: dateTime) ?? isoFractional.date(from: dateTime)
        }
        if let date = value.date { return dayOnly.date(from: date) }
        return nil
    }
}
