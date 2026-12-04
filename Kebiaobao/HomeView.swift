import SwiftUI

struct HomeView: View {

    @EnvironmentObject var store: Store
    @State private var sheet: HomeSheet?
    /// 每 30 秒走一次，用来刷新「距下一节」倒计时
    @State private var now = Date()
    /// 「接下来」里选中的日期
    @State private var upcomingSel: Date?
    /// 正在调课的那一节课
    @State private var moving: MoveTarget?

    private let ticker = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    enum HomeSheet: Identifiable, Hashable {
        case addCourse, checkIn(LessonTemplate, Date), ledger
        case manual(LessonTemplate, Date, Store.ManualOp)
        var id: String {
            switch self {
            case .addCourse: return "add"
            case .checkIn(let t, let d): return "ci-\(t.id)-\(d.timeIntervalSince1970)"
            case .manual(let t, let d, let op): return "mn-\(t.id)-\(d.timeIntervalSince1970)-\(op)"
            case .ledger: return "ledger"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KB.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 14) {
                        header
                        todayLessonsCard
                        upcomingCard
                        statCard
                        todayCard
                        Color.clear.frame(height: 80)
                    }
                    .padding(.horizontal, 16)
                }
                .safeAreaInset(edge: .top) { Color.clear.frame(height: 0) }
                .onReceive(ticker) { now = $0 }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $sheet) { s in
                switch s {
                case .addCourse: CourseEditorView(course: nil)
                case .checkIn(let t, let d): CheckInSheet(template: t, date: d)
                case .manual(let t, let d, let op):
                    if s == .manual(t, d, op) {
                        ManualEntryEditorView(
                            preset: (t.courseID, op, t.deduct, d),
                            onDone: { sheet = nil }
                        )
                    } else {
                        EmptyView()
                    }
                case .ledger: LedgerListView(courseID: nil)
                }
            }
            .sheet(item: $moving) { target in
                MoveLessonView(target: target) { moving = nil }
            }
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Menu {
                Button {
                    store.allBabies = true; store.save()
                } label: {
                    Label("全部宝贝", systemImage: store.allBabies ? "checkmark" : "square.grid.2x2")
                }
                Divider()
                ForEach(store.babies) { b in
                    Button {
                        store.allBabies = false
                        store.currentBabyID = b.id; store.save()
                    } label: {
                        Label(b.name, systemImage: (!store.allBabies && b.id == store.currentBabyID) ? "checkmark" : "person")
                    }
                }
                Divider()
                NavigationLink { BabyManageView() } label: {
                    Label("宝贝管理", systemImage: "person.2")
                }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(KB.accentGradient).frame(width: 40, height: 40)
                        if store.allBabies {
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.system(.callout, weight: .semibold))
                                .foregroundStyle(KB.onAccent)
                        } else {
                            Text(String(store.currentBaby?.name.prefix(1) ?? "宝"))
                                .font(.system(.title3, weight: .bold))
                                .foregroundStyle(KB.onAccent)
                        }
                    }
                    .shadow(color: KB.accent.opacity(0.28), radius: 6, x: 0, y: 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.allBabies ? "全部宝贝" : (store.currentBaby?.name ?? "宝贝"))
                            .font(.system(.title2, weight: .bold))
                            .foregroundStyle(KB.text)
                        if store.allBabies {
                            Text("\(store.babies.count) 个宝贝 · \(store.courses(for: nil).count) 门课程")
                                .font(.system(.caption2)).foregroundStyle(KB.dim)
                        } else {
                            // 副标题给当天有效信息，生日对日常使用没帮助
                            Text(todaySummary)
                                .font(.system(.caption2)).foregroundStyle(KB.dim)
                        }
                    }
                    Image(systemName: "chevron.down")
                        .font(.system(.caption2, weight: .semibold))
                        .foregroundStyle(KB.dim)
                }
            }
            Spacer()
            Button { sheet = .ledger } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(.body, weight: .medium))
                    .foregroundStyle(KB.accent)
                    .frame(width: 44, height: 44)
                    .background(KB.accentSoft)
                    .clipShape(Circle())
            }
        }
        .padding(.top, 6)
    }

    // MARK: - 统计

    /// 头像下的副标题：「今天 2 节课 · 3 门在读」
    private var todaySummary: String {
        let today = KBDate.day(now)
        let n = store.planned(on: today, babyID: store.scope).count
        let active = store.courses(for: store.scope).filter { store.remaining($0) > 0 }.count
        return n == 0 ? "今天没有课 · \(active) 门在读" : "今天 \(n) 节课 · \(active) 门在读"
    }

    /// 今天还没上的最近一节，返回「距钢琴 1 小时 20 分」
    private func nextLessonHint(_ items: [Store.PlannedLesson]) -> String? {
        var best: (Date, Store.PlannedLesson)?
        for p in items {
            let s = p.daySlot
            var comps = KBDate.cal.dateComponents([.year, .month, .day], from: now)
            comps.hour = s.hour
            comps.minute = s.minute
            guard let at = KBDate.cal.date(from: comps), at > now else { continue }
            if best == nil || at < best!.0 { best = (at, p) }
        }
        guard let (at, p) = best else { return nil }
        let mins = max(1, Int(at.timeIntervalSince(now) / 60))
        let name = store.course(p.template.courseID)?.name ?? "课程"
        if mins < 60 { return "距 \(name) \(mins) 分钟" }
        let h = mins / 60, m = mins % 60
        return m == 0 ? "距 \(name) \(h) 小时" : "距 \(name) \(h) 小时 \(m) 分"
    }

    private var statCard: some View {
        let list = store.courses(for: store.scope)
        let remain = store.totalRemaining(babyID: store.scope)
        let active = list.filter { store.remaining($0) > 0 }.count
        return HStack(spacing: 0) {
            statInline("\(list.count) 门", "课程")
            statDivider
            statInline("\(active) 门", "在读")
            statDivider
            statInline("\(remain) 节", "剩余", tint: remain <= 3 ? KB.danger : KB.accent)
        }
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity)
        .background(KB.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(KB.line, lineWidth: 1)
        )
    }

    private func statInline(_ value: String, _ label: String, tint: Color = KB.text) -> some View {
        HStack(spacing: 4) {
            Text(value)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(.caption2))
                .foregroundStyle(KB.dim)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle().fill(KB.line).frame(width: 1, height: 18)
    }

    // MARK: - 接下来 3 天

    /// 从明天起的 3 天：横向日期条 + 选中那天的课
    /// （今天单独在上一张卡片里，这里不重复）
    private var upcomingCard: some View {
        let base = KBDate.day(now)
        let days: [Date] = (1...3).compactMap {
            KBDate.cal.date(byAdding: .day, value: $0, to: base)
        }
        let sel = upcomingSel.flatMap { picked in
            days.first { KBDate.isSameDay($0, picked) }
        } ?? days[0]
        let items = store.planned(on: sel, babyID: store.scope)

        return Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(icon: "calendar.badge.clock", title: "接下来")
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { d in
                        dayChip(d, sel: sel)
                    }
                }
                if items.isEmpty {
                    Text("这天没有排课")
                        .font(.system(.caption)).foregroundStyle(KB.dim)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                        .id(sel) // 换日期时淡入
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(items) { p in
                            compactRow(p)
                        }
                    }
                    .id(sel) // 换日期时淡入
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                    .animation(.easeOut(duration: 0.2), value: sel)
                }
            }
        }
    }

    private func dayChip(_ d: Date, sel: Date) -> some View {
        let on = KBDate.isSameDay(d, sel)
        let n = store.planned(on: d, babyID: store.scope).count
        let diff = KBDate.cal.dateComponents([.day], from: KBDate.day(now), to: d).day ?? 0
        let label = diff == 1 ? "明天"
            : (diff == 2 ? "后天"
               : KBDate.weekdayName(KBDate.cal.component(.weekday, from: d)))
        return Button {
            upcomingSel = d
        } label: {
            VStack(spacing: 5) {
                Text(label)
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(on ? KB.accent : KB.text)
                HStack(spacing: 3) {
                    if n == 0 {
                        Text("无课")
                            .font(.system(size: 9))
                            .foregroundStyle(KB.dim)
                    } else {
                        ForEach(0..<min(n, 4), id: \.self) { _ in
                            Circle()
                                .fill(on ? KB.accent : KB.accent.opacity(0.5))
                                .frame(width: 4, height: 4)
                        }
                        if n > 4 {
                            Text("+\(n - 4)")
                                .font(.system(size: 9))
                                .foregroundStyle(KB.dim)
                        }
                    }
                }
                .frame(height: 10)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(on ? KB.accentSoft : KB.bg)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// 只读的紧凑行（操作入口在「今日课程」里）
    private func compactRow(_ p: Store.PlannedLesson) -> some View {
        let c = store.course(p.template.courseID)
        let s = p.daySlot
        let col = Color.course(c?.color ?? KBPalette.colors[0])
        return HStack(spacing: 8) {
            Circle().fill(col).frame(width: 7, height: 7)
            Text(s.timeText)
                .font(.system(.caption, weight: .semibold))
                .foregroundStyle(col)
            Text(c?.name ?? "课程")
                .font(.system(.subheadline))
                .foregroundStyle(KB.text)
            if p.isMoved { KBChip(text: "调课", tint: KB.makeupGold) }
            Spacer(minLength: 6)
            if !s.place.isEmpty {
                Text(s.place)
                    .font(.system(.caption2))
                    .foregroundStyle(KB.dim)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(col.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 今日 / 在读课程

    private var todayCard: some View {
        let list = store.courses(for: store.scope)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(icon: "book.closed", title: "在读课程") {
                    Button { sheet = .addCourse } label: {
                        Label("新增", systemImage: "plus")
                            .font(.system(.caption, weight: .semibold))
                            .foregroundStyle(KB.accent)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(KB.accentSoft)
                            .clipShape(Capsule())
                    }
                }
                if list.isEmpty {
                    VStack(spacing: 10) {
                        EmptyHint(icon: "book.closed", title: "还没有课程",
                                  message: "添加后就能排课、打卡、看进度")
                        KBButton(title: "添加课程", icon: "plus") { sheet = .addCourse }
                    }
                    .padding(.vertical, 4)
                } else {
                    ForEach(list) { c in
                        NavigationLink { CourseDetailView(course: c) } label: {
                            courseRow(c)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 今日课程

    private var todayLessonsCard: some View {
        // 用 now（30 秒 ticker）而不是 Date()，跟顶部「今天 N 节课」同源，
        // 否则跨零点时同屏两个「今天」会对不上
        let today = KBDate.day(now)
        let items = store.planned(on: today, babyID: store.scope)
        let lunar = Lunar.date(today)
        let term = Lunar.term(today)
        let badge = Holiday.badge(today)
        let skipped = store.isSkipped(today)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    SectionHeader(icon: skipped ? "calendar.badge.exclamationmark" : "sun.max",
                                  title: "今日课程")
                    if let badge {
                        Text(badge)
                            .font(.system(.caption2, weight: .semibold))
                            .foregroundStyle(Holiday.isHoliday(today) ? KB.holidayRed : KB.makeupGold)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background((Holiday.isHoliday(today) ? KB.holidayRed : KB.makeupGold).opacity(0.14))
                            .clipShape(Capsule())
                    }
                    if let term {
                        Text(term)
                            .font(.system(.caption2, weight: .semibold))
                            .foregroundStyle(KB.termBlue)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(KB.termBlue.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    if let lunar {
                        Text("\(lunar.monthName)月\(lunar.dayName)")
                            .font(.system(.caption2)).foregroundStyle(KB.dim)
                    }
                }
                // 距下一节还有多久：只在今天还有没上的课时显示
                if let hint = nextLessonHint(items) {
                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 10, weight: .semibold))
                        Text(hint)
                            .font(.system(.caption2, weight: .semibold))
                    }
                    .foregroundStyle(KB.warn)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(KB.warn.opacity(0.12))
                    .clipShape(Capsule())
                }
                if items.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: store.isSkipped(today) ? "calendar.badge.exclamationmark" : "sun.max")
                            .font(.system(.caption)).foregroundStyle(KB.accent)
                        Text(store.isSkipped(today) ? "法定节假日，不排课" : "今天没有课")
                            .font(.system(.caption)).foregroundStyle(KB.dim)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 14)
                } else {
                    ForEach(items) { p in
                        todayRow(p, date: today)
                    }
                    // 本来今天有课、但这天被调走的，给一条灰行 + 撤销
                    ForEach(store.movedOut(on: today, babyID: store.scope)) { item in
                        movedOutRow(item.template, item.move)
                    }
                }
            }
        }
    }

    /// 共用年卡：这一节是哪个宝宝上的（单宝贝课程返回 nil，不显示徽章）
    private func ownerName(_ t: LessonTemplate, _ c: Course) -> String? {
        guard let id = t.babyID ?? c.babyIDs.first else { return nil }
        return store.baby(id)?.name
    }

    private func todayRow(_ p: Store.PlannedLesson, date: Date) -> some View {
        let t = p.template
        let c = store.course(t.courseID)
        let s = p.daySlot
        let col = Color.course(c?.color ?? KBPalette.colors[0])
        let left = c.map { store.remaining($0) } ?? 0
        return HStack(spacing: 0) {
            ColorRail(color: col)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(c?.name ?? "课程")
                        .font(.system(.subheadline, weight: .semibold)).foregroundStyle(KB.text)
                    Text(s.timeText)
                        .font(.system(.caption, weight: .semibold)).foregroundStyle(col)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(col.opacity(0.13))
                        .clipShape(Capsule())
                    if p.isMoved { KBChip(text: "调课", tint: KB.makeupGold) }
                    if let c, c.babyIDs.count > 1, let n = ownerName(t, c) {
                        KBChip(text: n)
                    }
                    Spacer()
                    Text("剩余 \(left) 节")
                        .font(.system(.caption, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(left <= 3 ? KB.warn : KB.dim)
                }
                HStack(spacing: 10) {
                    if !s.teacher.isEmpty {
                        Label(s.teacher, systemImage: "person")
                            .font(.system(.caption)).foregroundStyle(KB.dim)
                    }
                    if !s.place.isEmpty {
                        Label(s.place, systemImage: "mappin.and.ellipse")
                            .font(.system(.caption)).foregroundStyle(KB.dim)
                    }
                    Spacer()
                }
                HStack(spacing: 10) {
                    KBButton(title: "请假", filled: false, tint: KB.dim) {
                        sheet = .manual(t, date, .leave)
                    }
                    KBButton(title: "打卡", icon: "checkmark.circle.fill", tint: col) {
                        sheet = .checkIn(t, date)
                    }
                    moveMenu(p, date: date, tint: col)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .background(col.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func courseRow(_ c: Course) -> some View {
        let used = store.consumed(c.id)
        let left = store.remaining(c)
        let poolName = c.poolID.flatMap { store.course($0)?.name }
        let col = Color.course(c.color)
        return HStack(spacing: 0) {
            ColorRail(color: col)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(c.name).font(.system(.subheadline, weight: .semibold)).foregroundStyle(KB.text)
                    if !c.tag.isEmpty { KBChip(text: c.tag, tint: col) }
                    Spacer()
                    Text("¥\(Int(c.pricePerLesson))/节")
                        .font(.system(.caption2)).foregroundStyle(KB.dim)
                    miniRing(left: left, total: c.total, color: col)
                }
                KBProgress(value: poolName == nil ? used : store.poolConsumed(store.pool(of: c.id)?.id ?? c.id),
                           total: store.pool(of: c.id)?.total ?? c.total,
                           color: left <= 3 ? KB.warn : col)
                HStack {
                    if let pn = poolName {
                        Text("本课已上 \(used) 节 · 共用「\(pn)」池内剩 \(left) 节")
                            .font(.system(.caption)).foregroundStyle(KB.dim)
                    } else {
                        Text("已上 \(used) / \(c.total) 节")
                            .font(.system(.caption)).foregroundStyle(KB.dim)
                    }
                    Spacer()
                    Text(left <= 0 ? "已完成" : "剩余 \(left) 节")
                        .font(.system(.caption, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(left <= 0 ? col : (left <= 3 ? KB.warn : KB.text))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .background(col.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// ⋯ 菜单：调课 / 撤销调课
    private func moveMenu(_ p: Store.PlannedLesson, date: Date, tint: Color) -> some View {
        Menu {
            Button {
                moving = MoveTarget(template: p.template, date: date)
            } label: {
                Label("调课到其他时间", systemImage: "arrow.left.arrow.right")
            }
            if let m = p.move {
                Button(role: .destructive) {
                    store.cancelMove(m.id)
                } label: {
                    Label("撤销这次调课", systemImage: "arrow.uturn.backward")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 44)
                .background(KB.card)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(KB.line, lineWidth: 1)
                )
        }
        .accessibilityLabel("更多操作")
    }

    /// 被调走的那节课：灰行 + 撤销
    private func movedOutRow(_ t: LessonTemplate, _ m: LessonMove) -> some View {
        let fromSlot = t.slot(for: KBDate.cal.component(.weekday, from: m.from))
        return HStack(spacing: 8) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(KB.dim)
            Text("\(store.course(t.courseID)?.name ?? "课程") \(fromSlot.timeText)")
                .font(.system(.caption))
                .foregroundStyle(KB.dim)
                .strikethrough()
            Spacer(minLength: 6)
            Text("已调至 \(KBDate.ymd.string(from: m.to).suffix(5)) \(m.timeText)")
                .font(.system(.caption2))
                .foregroundStyle(KB.dim)
            Button("撤销") { store.cancelMove(m.id) }
                .font(.system(.caption2, weight: .semibold))
                .foregroundStyle(KB.accent)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(KB.bg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// 剩余课时迷你环：外圈是已上比例，中间是剩余数字
    private func miniRing(left: Int, total: Int, color: Color) -> some View {
        let used = total > 0 ? Double(max(0, total - left)) / Double(total) : 1
        return ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: 2.4)
            Circle()
                .trim(from: 0, to: min(1, max(0, used)))
                .stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(max(0, left))")
                .font(.system(size: 9, weight: .bold))
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .foregroundStyle(color)
                .padding(.horizontal, 2)
        }
        .frame(width: 24, height: 24)
        .accessibilityLabel("剩余 \(max(0, left)) 节")
    }
}
