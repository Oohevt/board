import Foundation
import Testing
@testable import Board

@Test(.enabled(if: ProcessInfo.processInfo.environment["BOARD_TEST_AGY"] == "1"))
func installedAntigravity() async throws {
    let snap = await AntigravityProvider().fetch(cached: nil)
    #expect(snap.health == .live)
    #expect(!snap.rows.isEmpty)
    #expect(Set(snap.rows.map(\.id)).count == snap.rows.count)
    print("Antigravity", snap.sourceLabel ?? "unavailable", "rows", snap.rows.count)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["BOARD_TEST_AGY"] == "1"))
func installedCLI() async throws {
    let binary = try #require(AntigravityProvider.findAgyBinary())
    let result = await AntigravityProvider().fetchViaAgyCLI(binary: binary, now: Date())
    let snap = try #require(result)
    #expect(snap.health == .live)
    #expect(!snap.rows.isEmpty)
    print("agy CLI rows", snap.rows.count)
}
