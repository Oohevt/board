import Foundation
import Testing
@testable import Board

private final class LocalResponse: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let key = request.value(forHTTPHeaderField: "Authorization") ?? ""
        let body: String
        var status = 200
        if url.path.hasSuffix("/usage") {
            body = #"{"rate_limit":{"primary_window":{"limit_window_seconds":18000},"secondary_window":{"limit_window_seconds":604800,"used_percent":94}}}"#
        } else if key == "Bearer timeout" {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        } else if key == "Bearer bad" {
            body = "{}"
        } else if key == "Bearer rejected" {
            status = 403
            body = "{}"
        } else if key == "Bearer partial" {
            body = #"{"has_more":true,"data":[{"results":[]}]}"#
        } else if key == "Bearer currency" {
            body = #"{"has_more":false,"data":[{"results":[{"amount":{"value":20,"currency":"eur"}}]}]}"#
        } else if url.query?.contains("page=next") == true {
            body = #"{"has_more":false,"data":[{"results":[{"amount":{"value":12.5,"currency":"usd"}}]}]}"#
        } else {
            body = #"{"has_more":true,"next_page":"next","data":[{"results":[{"amount":{"value":"30","currency":"usd"}}]}]}"#
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

struct ProviderTests {
    private func fetch(_ key: String) async -> ProviderCardSnapshot {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LocalResponse.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let provider = CodexProvider(session: session) {
            (Data(#"{"tokens":{"access_token":"fixture","account_id":"demo"}}"#.utf8), key)
        }
        var cache = sample([QuotaRow(id: "codex-api-credit", label: "API", remainingPercent: 4,
                                     resetAt: .distantPast, isCompactStrip: true)])
        cache.accountScope = accountScope("demo")
        return await provider.fetch(cached: cache)
    }

    @Test(arguments: ["bad", "timeout", "rejected", "partial", "currency"])
    func invalidCosts(_ key: String) async {
        let s = await fetch(key)
        #expect(s.rows.map(\.label) == ["7d"])
        #expect(s.apiSpend == nil)
        #expect(s.extraMetrics.first?.id == "codex-api-error")
    }

    @Test func paginationAndMissingUsage() async {
        let s = await fetch("ok")
        #expect(s.apiSpend?.amount == 42.5)
        #expect(s.rows.map(\.label) == ["7d", "API"])
        #expect(s.rows.first?.remainingPercent == 6)
        #expect(s.rows.last?.detailText == "$57.5 / $100")
    }

    @Test func shortFebruary() throws {
        let anchor = try #require(ISO8601Parser.parse("2026-01-31T08:00:00Z"))
        let march = try #require(ISO8601Parser.parse("2026-03-01T00:00:00Z"))
        let range = CodexProvider.billingCycleRange(anchor: anchor, now: march)
        #expect(range.start == ISO8601Parser.parse("2026-02-28T08:00:00Z"))
        #expect(range.resetAt == ISO8601Parser.parse("2026-03-31T08:00:00Z"))
        #expect(CodexProvider.billingCycleRange(anchor: nil, now: march).start == march)
    }

    @Test func cursorOverallAndCost() throws {
        let auth = CursorResolvedAuth(cookieHeader: "mock", sourceLabel: "test", cachedPlan: nil, expiresAt: nil)
        let data = Data(#"{"individualUsage":{"plan":{},"overall":{"used":60,"limit":100},"onDemand":{"used":210}}}"#.utf8)
        let s = try CursorProvider().parse(data, auth: auth, cached: nil, now: Date())
        #expect(s.rows.first?.remainingPercent == 40)
        #expect(s.extraMetrics.first?.valueText == "$2.10")
    }

    @Test func grokLocalAccount() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let slot = "ONQW4ZBOMNWGSZLOOQXHG3DJMNSS4Y3MNFSW45BNNVSXIYJOMFRWG33VNZ2C243MN52A.blob"
        let accountA = "ONQW4ZBOMNWGSZLOOQXHG3DJMNSS4YLDMNXXK3TUFZAS453FMVVWY6JNOVZWCZ3FFZRWCY3IMU.blob"
        let accountB = "ONQW4ZBOMNWGSZLOOQXHG3DJMNSS4YLDMNXXK3TUFZBC453FMVVWY6JNOVZWCZ3FFZRWCY3IMU.blob"
        let now = Date(timeIntervalSince1970: 1900000000)
        let usage = Data(#"{"value":{"kind":"present","expiresAtMs":1900001000000,"reading":{"readAtMs":1899999000000,"usage":{"percentUsed":97,"nextResetMs":1899999900000}}}}"#.utf8)
        try Data(#"{"value":"A"}"#.utf8).write(to: dir.appendingPathComponent(slot))
        try usage.write(to: dir.appendingPathComponent(accountB))
        func read() -> ProviderCardSnapshot? {
            GrokBotProvider.readLocalPersistenceSnapshot(directoryPath: dir.path, cached: nil, now: now)
        }
        #expect(read() == nil)
        try Data("invalid".utf8).write(to: dir.appendingPathComponent(accountA))
        #expect(read() == nil)
        try usage.write(to: dir.appendingPathComponent(accountA))
        #expect(read()?.isDimmed == true)
    }

    @Test func cliTextResponse() throws {
        let data = Data(#"{"status":"ok","response":"usage","command":{"name":"usage","data":{"groups":[{"name":"Gemini","buckets":[{"id":"session","window":"5h","remaining_fraction":0.32}]}]}}}"#.utf8)
        let snap = try #require(AntigravityProvider().parseQuotaSummaryJSON(data, sourceLabel: "test", now: Date()))
        #expect(snap.rows.first?.remainingPercent == 32)
        #expect(snap.rows.first?.label == "Gemini · 5h")
    }

    @Test func separatePools() throws {
        let data = Data(#"{"groups":[{"displayName":"Gemini","buckets":[{"id":"5h","remainingFraction":0.8}]},{"displayName":"Claude","buckets":[{"id":"5h","remainingFraction":0.05}]}]}"#.utf8)
        let snap = try #require(AntigravityProvider().parseQuotaSummaryJSON(data, sourceLabel: "fixture", now: Date()))
        #expect(Set(snap.rows.map(\.id)).count == 2)
        #expect(snap.rows.map(\.remainingPercent) == [80, 5])
    }

    @Test func subprocessFailureAndTimeout() async {
        let dir = FileManager.default.temporaryDirectory
        for path in ["/nonexistent-board-cli", "/bin/sleep"] {
            let result = await AntigravityProvider.runSubprocess(binary: path, arguments: ["2"],
                workingDir: dir, stubDir: dir.path, timeout: 0.1)
            #expect(result == nil)
        }
    }
}
