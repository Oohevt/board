import Foundation

protocol QuotaProvider: Sendable {
    var id: ProviderID { get }
    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot
}

enum ProviderRegistry {
    static let all: [ProviderID: any QuotaProvider] = [
        .cursor: CursorProvider(),
        .grokBot: GrokBotProvider(),
        .codex: CodexProvider(),
        .antigravity: AntigravityProvider()
    ]

    static func provider(for id: ProviderID) -> any QuotaProvider {
        all[id]!
    }
}

enum BoardHTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        return URLSession(configuration: config)
    }()

    static func formatUSD(cents: Double) -> String {
        let dollars = cents / 100.0
        if dollars.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "$%.0f", dollars)
        }
        return String(format: "$%.2f", dollars)
    }

    static func describeError(_ error: Error) -> String {
        if let err = error as? DecodingError {
            switch err {
            case .keyNotFound(let key, _):
                return "数据解析异常 (missing \(key.stringValue))"
            case .typeMismatch(_, let ctx):
                let path = ctx.codingPath.map(\.stringValue).joined(separator: ".")
                return "数据解析异常 (type @ \(path))"
            case .valueNotFound(_, let ctx):
                let path = ctx.codingPath.map(\.stringValue).joined(separator: ".")
                return "数据解析异常 (null @ \(path))"
            case .dataCorrupted:
                return "数据解析异常 (invalid JSON)"
            @unknown default:
                return "数据解析异常"
            }
        }
        if let err = error as? URLError {
            switch err.code {
            case .notConnectedToInternet: return "网络未连接"
            case .timedOut: return "请求超时"
            case .cannotFindHost, .cannotConnectToHost: return "无法连接服务器"
            case .networkConnectionLost: return "网络连接中断"
            default: return "网络错误 (\(err.code.rawValue))"
            }
        }
        return "请求失败"
    }

    static func formatPlanName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }
        switch normalized {
        case "pro_plus", "proplus", "pro+": return "Pro+"
        case "prolite", "pro_lite": return "Pro Lite"
        case "pro": return "Pro"
        case "plus": return "Plus"
        case "ultra", "google ai ultra", "ai ultra": return "AI Ultra"
        case "google ai pro", "ai pro": return "AI Pro"
        case "team": return "Team"
        case "enterprise": return "Enterprise"
        case "business": return "Business"
        case "free": return "Free"
        default:
            return raw
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "-", with: " ")
                .capitalized
                .replacingOccurrences(of: " Ai ", with: " AI ")
                .replacingOccurrences(of: " Gpt", with: " GPT")
        }
    }
}
