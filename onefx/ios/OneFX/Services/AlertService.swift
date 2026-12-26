import BackgroundTasks
import Foundation
import UserNotifications

/// 到價通知：背景定時取得匯率，到價時發出本機通知（不需要推播伺服器）。
enum AlertService {
    static let taskID = "com.onefx.app.refresh"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// 執行時機由 iOS 決定，最快約每 4 小時一次
    static func schedule(ifNeeded alerts: [RateAlert]) {
        guard alerts.contains(where: { $0.triggeredAt == nil }) else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = .now.addingTimeInterval(4 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// 比對目標匯率，回傳更新後的清單與已到價的項目
    static func evaluate(_ alerts: [RateAlert], rates: [String: Decimal], now: Date = .now) -> (alerts: [RateAlert], hits: [(RateAlert, Decimal)]) {
        let converter = Converter(rates: rates)
        var hits: [(RateAlert, Decimal)] = []
        let updated = alerts.map { alert -> RateAlert in
            guard let rate = converter.rate(from: alert.from, to: alert.to), alert.isHit(rate) else { return alert }
            var alert = alert
            alert.triggeredAt = now
            hits.append((alert, rate))
            return alert
        }
        return (updated, hits)
    }

    static func notify(_ hits: [(RateAlert, Decimal)]) async {
        for (alert, rate) in hits {
            let content = UNMutableNotificationContent()
            content.title = "\(alert.from) 已到價"
            content.body = "1 \(alert.from) = \(Format.rate(rate)) \(alert.to)（目標 \(Format.rate(alert.target))）"
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id.uuidString, content: content, trigger: nil))
        }
    }

    static func backgroundRefresh(store: LocalStore = LocalStore()) async {
        guard let snapshot = try? await RateService().latest() else {
            schedule(ifNeeded: store.load(Preferences.self, .preferences)?.alerts ?? [])
            return
        }
        store.save(snapshot, .rates)
        guard var prefs = store.load(Preferences.self, .preferences) else { return }
        let result = evaluate(prefs.alerts, rates: snapshot.rates)
        if !result.hits.isEmpty {
            prefs.alerts = result.alerts
            store.save(prefs, .preferences)
            await notify(result.hits)
        }
        schedule(ifNeeded: prefs.alerts)
    }
}
