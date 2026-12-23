import Foundation
import Observation
import Supabase

enum AppDeepLink: Equatable, Sendable {
    case home
    case calendar
    case report
    case scheda(Int)
    case authCallback(URL)
}

@MainActor
@Observable
final class AppDeepLinkRouter {
    var pendingRoute: AppDeepLink?

    static func parse(_ url: URL) -> AppDeepLink? {
        guard url.scheme?.lowercased() == "noexcuses" else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let raw = url.absoluteString.lowercased()

        if host == "auth-callback"
            || raw.contains("access_token=")
            || raw.contains("refresh_token=")
            || raw.contains("type=recovery")
            || raw.contains("code=")
        {
            return .authCallback(url)
        }

        switch host {
        case "scheda":
            let pathId = url.pathComponents
                .first { $0 != "/" && !$0.isEmpty }
                .flatMap(Int.init)
            if let id = pathId {
                return .scheda(id)
            }
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                let queryId = components.queryItems?.first(where: { $0.name == "id" })?.value.flatMap(Int.init)
            {
                return .scheda(queryId)
            }
            return nil
        case "calendar":
            return .calendar
        case "report":
            return .report
        case "home":
            return .home
        default:
            return nil
        }
    }

    func handle(_ url: URL) {
        guard let route = Self.parse(url) else { return }
        switch route {
        case .authCallback(let callbackURL):
            SupabaseManager.shared.client?.handle(callbackURL)
        case .home, .calendar, .report, .scheda:
            pendingRoute = route
        }
    }

    @discardableResult
    func consumeRoute() -> AppDeepLink? {
        defer { pendingRoute = nil }
        return pendingRoute
    }
}
