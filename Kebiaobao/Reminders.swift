import Foundation
import UserNotifications

/// 排课提醒：把排课模板的「提前提醒」落成本地通知（按星期重复）
enum KBReminder {
    private static let prefix = "kb.lesson."

    /// iOS 对单个 App 的待发通知上限。超出的会被系统静默丢弃，
    /// 表现为「提醒偶尔不响」，所以这里主动截断并把丢了几条报回去。
    static let maxPending = 64

    /// 请求权限（首次会弹系统框）；授权结果回来后回调
    static func requestAuth(then done: (() -> Void)? = nil) {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
                DispatchQueue.main.async { done?() }
            }
    }

    /// 按当前排课重建全部提醒。无权限时静默失败。
    /// 说明：按星期重复的通知无法跳过个别日期，且 iOS 对单个 App 的待发通知上限为 64 条，
    /// 因此不能改成「未来 N 天逐日通知」来跳过节假日 —— 节假日当天的提醒仍会照常响。
    /// 节假日的排课抑制在 Store.lessons(on:) 与 CalendarSync 里生效。
    ///
    /// - Parameter completion: 主线程回调（已注册条数, 因超限被丢弃条数）
    static func sync(templates: [LessonTemplate], courses: [Course],
                     completion: ((_ scheduled: Int, _ dropped: Int) -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional else {
                DispatchQueue.main.async { completion?(0, 0) }
                return
            }
            // 名字查表：原来每个模板都 courses.first{} 扫一遍，是 O(模板 × 课程)
            let names = Dictionary(courses.filter { !$0.archived }.map { ($0.id, $0.name) },
                                   uniquingKeysWith: { a, _ in a })

            center.getPendingNotificationRequests { pending in
                let stale = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
                center.removePendingNotificationRequests(withIdentifiers: stale)

                var reqs: [UNNotificationRequest] = []
                for t in templates {
                    guard let name = names[t.courseID], t.remindMinutes > 0 else { continue }
                    for slot in t.orderedSlots {
                        // 提醒时间 = 上课时间 - 提前分钟；跨零点则回退到前一天
                        var mins = slot.hour * 60 + slot.minute - t.remindMinutes
                        var weekday = slot.weekday
                        while mins < 0 { mins += 1440; weekday -= 1 }
                        if weekday < 1 { weekday += 7 }

                        var dc = DateComponents()
                        dc.weekday = weekday
                        dc.hour = mins / 60
                        dc.minute = mins % 60
                        let trigger = UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)

                        let content = UNMutableNotificationContent()
                        content.title = "\(name) 上课提醒"
                        content.body = "\(t.remindMinutes) 分钟后在\(slot.place.isEmpty ? "上课地点" : slot.place)上课"
                            + (slot.teacher.isEmpty ? "" : " · \(slot.teacher)")
                        content.sound = .default

                        reqs.append(UNNotificationRequest(
                            identifier: "\(prefix)\(t.id.uuidString)-\(slot.weekday)",
                            content: content, trigger: trigger))
                    }
                }
                // 超限截断（保持排课顺序，先登记的优先）
                let kept = Array(reqs.prefix(maxPending))
                let dropped = reqs.count - kept.count
                for r in kept { center.add(r, withCompletionHandler: nil) }
                DispatchQueue.main.async { completion?(kept.count, dropped) }
            }
        }
    }
}
