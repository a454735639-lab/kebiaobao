import Foundation

/// 中国法定节假日 / 调休数据（**纯本地**）。
///
/// 数据源：`Resources/holidays.json`，构建时由 `tools/update_holidays.py`
/// 从 timor.tech 整理好打进 bundle。App 运行期**不发起任何网络请求**。
///
/// 每年国务院发布次年安排后，重新跑一次 `tools/update_holidays.py` 再发版即可。
enum Holiday {
    struct Day: Codable {
        var holiday: Bool   // true=放假，false=补班
        var name: String    // 「春节」「春节后补班」
        var target: String  // 补班对应的节日
    }

    /// key = "yyyy-MM-dd"
    private static let table: [String: Day] = {
        guard let url = Bundle.main.url(forResource: "holidays", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode([String: Day].self, from: data)
        else { return [:] }
        return d
    }()

    /// 数据覆盖的年份。缓存，避免每次日期渲染都遍历全表。
    static let coveredYears: [Int] =
        Set(table.keys.compactMap { Int($0.prefix(4)) }).sorted()

    /// 数据覆盖到的最后一年（无数据时为 nil）
    static var latestCoveredYear: Int? { coveredYears.last }

    /// 当前日期是否已超出数据覆盖范围 —— 超出后会退化成 `fallbackInfo`，
    /// 只有单日节日、没有国务院的调休安排。UI 应据此提示用户升级。
    static func isOutdated(on date: Date = Date()) -> Bool {
        guard let latest = latestCoveredYear else { return true }
        let y = KBDate.cal.component(.year, from: date)
        return y > latest
    }

    /// yyyy-MM-dd。原来走 DateFormatter，而 `resolved` 在每个日期格子上都会被调用
    /// （月历 42 格 × badge/isHoliday/label 各一次），格式化器开销占了渲染时间的大头。
    /// 改成直接拼字符串：语义相同，快一个数量级。
    private static func key(for date: Date) -> String {
        let c = KBDate.cal.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return "" }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// 数据未覆盖的年份用的保守回退：只算**节日当天**，不含国务院的调休安排。
    /// 依据是固定公历日 + 农历节日（农历初一等），因此不会凭空多放假、也不会漏掉当天。
    /// 数据补齐后（tools/update_holidays.py）此分支自动失效。
    private static func fallbackInfo(_ date: Date) -> Day? {
        let c = KBDate.cal.dateComponents([.year, .month, .day], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }
        guard !coveredYears.contains(y) else { return nil }

        // 固定公历节日
        switch (m, d) {
        case (1, 1):  return Day(holiday: true, name: "元旦", target: "")
        case (5, 1):  return Day(holiday: true, name: "劳动节", target: "")
        case (10, 1), (10, 2), (10, 3):
            return Day(holiday: true, name: "国庆节", target: "")
        default: break
        }
        // 农历节日（当天）
        if let l = Lunar.date(date) {
            if l.month == 1 && !l.leap && (1...3).contains(l.day) {
                return Day(holiday: true, name: "春节", target: "")
            }
            if l.month == 5 && !l.leap && l.day == 5 {
                return Day(holiday: true, name: "端午节", target: "")
            }
            if l.month == 8 && !l.leap && l.day == 15 {
                return Day(holiday: true, name: "中秋节", target: "")
            }
        }
        // 清明（节气当天）
        if Lunar.term(date) == "清明" {
            return Day(holiday: true, name: "清明节", target: "")
        }
        return nil
    }

    private static func resolved(_ date: Date) -> Day? {
        table[key(for: date)] ?? fallbackInfo(date)
    }

    /// 是否法定放假日
    static func isHoliday(_ date: Date) -> Bool { resolved(date)?.holiday == true }


    /// 节日全名 → 短标签。原来只做「去掉"节"字」再截两位，
    /// 于是「春节」被削成「春」、「初一」被削成「初」。这里给个显式表兜底。
    private static let shortNames: [String: String] = [
        "元旦": "元旦", "除夕": "除夕", "春节": "春节",
        "清明节": "清明", "劳动节": "劳动", "端午节": "端午",
        "中秋节": "中秋", "国庆节": "国庆",
    ]

    /// 短标签，显示在日期下面：休 / 班 / 节名
    static func badge(_ date: Date) -> String? {
        guard let i = resolved(date) else { return nil }
        // 补班日 holiday == false，统一给「班」
        guard i.holiday else { return "班" }
        let n = shortNames[i.name] ?? i.name.replacingOccurrences(of: "节", with: "")
        return n.isEmpty ? "休" : String(n.prefix(2))
    }

    /// 完整描述：「春节 放假」「春节后补班」
    static func label(_ date: Date) -> String? {
        guard let i = resolved(date) else { return nil }
        return i.holiday ? "\(i.name) 放假" : i.name
    }
}
