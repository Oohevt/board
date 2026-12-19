import Foundation
import UserNotifications

enum NotificationPermissionResult: Sendable {
    case granted
    case denied(String)
    case unavailable(String)
}

@MainActor
final class LowQuotaNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LowQuotaNotifier()

    private let defaults: UserDefaults
    private let sentKeysStorageKey = "board.lowQuotaNotifiedCycles"
    private let maxStoredKeys = 120
    private var sentKeys: Set<String>
    private var pending = Set<String>()
    private var delegateInstalled = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.stringArray(forKey: sentKeysStorageKey) ?? []
        self.sentKeys = Set(saved)
        super.init()
    }

    static var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
            && Bundle.main.bundleIdentifier != nil
    }

    func installDelegateIfNeeded() {
        guard Self.isBundledApp, !delegateInstalled else { return }
        delegateInstalled = true
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func requestPermissionIfNeeded() async -> NotificationPermissionResult {
        guard Self.isBundledApp else {
            return .unavailable("打包为 .app 后即可启用系统通知")
        }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .granted
        case .denied:
            return .denied("请在「系统设置 → 通知 → Board」中开启通知权限")
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                return granted
                    ? .granted
                    : .denied("未授予通知权限，可在「系统设置 → 通知 → Board」中开启")
            } catch {
                return .denied("请求通知权限失败")
            }
        @unknown default:
            return .denied("当前系统不支持通知授权")
        }
    }

    func evaluate(
        snapshots: [ProviderID: ProviderCardSnapshot],
        visibleProviders: [ProviderID],
        threshold: Double,
        enabled: Bool,
        now: Date = Date()
    ) {
        guard enabled, Self.isBundledApp else { return }

        installDelegateIfNeeded()
        var proposed = sentKeys
        let deliveries = Self.computeDeliveries(
            snapshots: snapshots,
            visibleProviders: visibleProviders,
            threshold: threshold,
            sentKeys: &proposed,
            now: now
        )
        let retained = sentKeys.intersection(proposed)
        if retained != sentKeys {
            sentKeys = retained
            persistSentKeys()
        }

        guard !deliveries.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        for delivery in deliveries {
            let content = UNMutableNotificationContent()
            content.title = delivery.title
            content.body = delivery.body
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "board.lowquota.\(delivery.cycleKey)",
                content: content,
                trigger: nil
            )
            Task {
                await submit(delivery.cycleKey) { try await center.add(request) }
            }
        }
    }

    func submit(_ key: String, send: @MainActor () async throws -> Void) async {
        guard !sentKeys.contains(key), pending.insert(key).inserted else { return }
        defer { pending.remove(key) }
        do {
            try await send()
            sentKeys.insert(key)
            persistSentKeys()
        } catch {
            // 未成功提交给系统，下一次刷新时仍可重试。
            return
        }
    }

    struct Delivery: Equatable, Sendable {
        let cycleKey: String
        let title: String
        let body: String
    }

    static func computeDeliveries(
        snapshots: [ProviderID: ProviderCardSnapshot],
        visibleProviders: [ProviderID],
        threshold: Double,
        sentKeys: inout Set<String>,
        now: Date = Date()
    ) -> [Delivery] {
        var deliveries: [Delivery] = []

        for providerID in visibleProviders {
            guard let snapshot = snapshots[providerID], case .live = snapshot.health else {
                continue
            }

            for row in snapshot.rows where row.isCurrent(at: now) {
                let scope = (row.isSlimStrip ? snapshot.apiSpend?.scope : snapshot.accountScope) ?? "-"
                let keyPrefix = "\(scope)|\(providerID.rawValue)|\(row.id)|"
                let cycleKey = scope + "|" + makeCycleKey(providerID: providerID, row: row)

                if row.remainingPercent < threshold {
                    guard !sentKeys.contains(cycleKey) else { continue }
                    // 进入新重置周期时清理该行旧周期的记录，避免长期累积
                    sentKeys = sentKeys.filter { !$0.hasPrefix(keyPrefix) }
                    sentKeys.insert(cycleKey)

                    let percent = Int(row.remainingPercent.rounded())
                    let countdown = row.countdownText(now: now)
                    let body: String
                    if countdown.isEmpty {
                        body = "\(row.label) 仅剩 \(percent)%"
                    } else {
                        body = "\(row.label) 仅剩 \(percent)%，约 \(countdown) 后重置"
                    }
                    deliveries.append(Delivery(
                        cycleKey: cycleKey,
                        title: "\(providerID.displayName) 额度提醒",
                        body: body
                    ))
                } else if row.resetAt == nil && row.remainingPercent >= threshold + 5 {
                    // 没有重置时间戳的窗口，在恢复到阈值以上 5% 后允许下次重新提醒
                    sentKeys = sentKeys.filter { !$0.hasPrefix(keyPrefix) }
                }
            }
        }

        return deliveries
    }

    static func makeCycleKey(providerID: ProviderID, row: QuotaRow) -> String {
        let cycleToken: String
        if let resetAt = row.resetAt {
            // 按 10 分钟分桶，避免接口返回的重置时间秒级漂移导致重复推送
            let bucket = Int(round(resetAt.timeIntervalSince1970 / 600.0))
            cycleToken = "t\(bucket)"
        } else {
            let fallback = row.resetFallbackText?.trimmingCharacters(in: .whitespacesAndNewlines)
            cycleToken = (fallback?.isEmpty == false) ? fallback! : "static"
        }
        return "\(providerID.rawValue)|\(row.id)|\(cycleToken)"
    }

    private func persistSentKeys() {
        var list = Array(sentKeys)
        if list.count > maxStoredKeys {
            list = Array(list.sorted().suffix(maxStoredKeys))
            sentKeys = Set(list)
        }
        defaults.set(list, forKey: sentKeysStorageKey)
    }
}
