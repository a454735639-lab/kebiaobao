import SwiftUI
import Charts

// MARK: - 课程详情

struct CourseDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let course: Course

    @State private var edit = false
    @State private var addTemplate = false
    @State private var editingTemplate: LessonTemplate?
    @State private var deletingTemplate: LessonTemplate?
    @State private var confirmDelete = false
    @State private var renew = false
    @State private var shareItem: MeView.ShareItem?

    private var current: Course { store.course(course.id) ?? course }

    var body: some View {
        ZStack {
            KB.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    progressCard
                    infoCard
                    if current.isPool {
                        poolCoursesCard
                    } else {
                        templateCard
                    }
                    ledgerCard
                    KBButton(title: "导出本课程 Excel", icon: "square.and.arrow.up",
                             filled: false) { exportCourse() }
                    KBButton(title: current.archived ? "恢复课程" : "结课归档",
                             icon: "archivebox",
                             filled: false) { store.setArchived(current.id, !current.archived) }
                    KBButton(title: "删除课程", filled: false, tint: KB.danger) {
                        confirmDelete = true
                    }
                    Color.clear.frame(height: 30)
                }
                .padding(16)
            }
        }
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("编辑") { edit = true }
            }
        }
        .sheet(isPresented: $edit) { CourseEditorView(course: current) }
        .sheet(isPresented: $addTemplate) { TemplateEditorView(template: nil, courseID: current.id) }
        .sheet(item: $editingTemplate) { t in
            TemplateEditorView(template: t, courseID: current.id)
        }
        .sheet(isPresented: $renew) { RenewSheet(course: current) }
        .sheet(item: $shareItem) { item in ShareSheet(url: item.url) }
        .alert("删除这条排课？", isPresented: Binding(
            get: { deletingTemplate != nil },
            set: { if !$0 { deletingTemplate = nil } }
        )) {
            Button("取消", role: .cancel) { deletingTemplate = nil }
            Button("删除", role: .destructive) {
                if let t = deletingTemplate {
                    store.deleteTemplate(t.id)
                }
                deletingTemplate = nil
            }
        } message: {
            Text("已记过的流水不受影响。")
        }
        .alert("删除课程？", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                store.deleteCourse(current.id)
                dismiss()
            }
        } message: {
            Text("将同时删除该课程的排课与全部课时流水，不可恢复。删除前会自动备份，可在「我的 → 备份与恢复」里还原。")
        }
    }

    private var progressCard: some View {
        // 挂年卡的课：进度走池子口径（多门课多宝宝共用一张卡）
        let pool = store.pool(of: current.id) ?? current
        let used = store.poolConsumed(pool.id)
        let total = pool.total
        let left = max(0, total - used)
        let shared = pool.id != current.id
        let col = Color.course(current.color)
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(icon: "chart.pie.fill",
                              title: shared ? "课时进度 · 共用「\(pool.name)」" : "课时进度",
                              tint: col)
                Text("已上 \(used) / \(total) 节")
                    .font(.system(.caption))
                    .foregroundStyle(KB.dim)
                Text(left <= 3 ? "只剩 \(left) 节，该续费了" : "剩余价值 ¥\(String(format: "%.2f", store.remainingValue(current.id)))")
                    .font(.system(.caption, weight: left <= 3 ? .semibold : .regular))
                    .foregroundStyle(left <= 3 ? KB.warn : KB.dim)
                if shared {
                    Text("本课已上 \(store.consumed(current.id)) 节 · 池内 \(store.courses.filter { $0.poolID == pool.id && !$0.archived }.count) 门课共用")
                        .font(.system(.caption2))
                        .foregroundStyle(KB.dim)
                }
                HStack(spacing: 10) {
                    KBButton(title: "续费", filled: false, tint: col) { renew = true }
                    if !current.isPool {
                        KBButton(title: "加排课", icon: "calendar.badge.plus", tint: col) { addTemplate = true }
                    }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
            progressRing(used: used, total: total, left: left, color: col)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(col.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// 大进度环：外圈是已上比例，中间是剩余节数
    private func progressRing(used: Int, total: Int, left: Int, color: Color) -> some View {
        let ratio = total > 0 ? Double(max(0, min(used, total))) / Double(total) : 0
        return ZStack {
            Circle()
                .stroke(color.opacity(0.16), lineWidth: 7)
            Circle()
                .trim(from: 0, to: ratio)
                .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -1) {
                Text("\(left)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(left <= 3 ? KB.warn : color)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("剩余")
                    .font(.system(size: 9))
                    .foregroundStyle(KB.dim)
            }
        }
        .frame(width: 78, height: 78)
        .accessibilityLabel("剩余 \(left) 节，已上 \(used) 节，共 \(total) 节")
    }

    /// 年卡详情：列出挂在它下面的课程
    private var poolCoursesCard: some View {
        let attached = store.courses.filter { $0.poolID == current.id && !$0.archived }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(icon: "link", title: "共用这张年卡的课程")
                if attached.isEmpty {
                    EmptyHint(icon: "link.badge.plus", title: "还没课程挂在它下面",
                              message: "去「课程管理」把课程的「课时从哪扣」选到这张卡")
                } else {
                    ForEach(attached) { c in
                        HStack {
                            Circle().fill(Color.course(c.color)).frame(width: 8, height: 8)
                            Text(c.name).font(.system(.subheadline)).foregroundStyle(KB.text)
                            Spacer()
                            Text("\(store.babyNames(c.babyIDs)) · 本课已上 \(store.consumed(c.id)) 节")
                                .font(.system(.caption)).foregroundStyle(KB.dim)
                        }
                    }
                }
                Text("年卡不排课，只放总课时和有效期")
                    .font(.system(.caption2)).foregroundStyle(KB.dim)
            }
            .padding(.horizontal, 16)
        }
    }

    private var infoCard: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                row("类别标签", current.tag.isEmpty ? "—" : current.tag)
                Divider()
                row("单价", "¥\(String(format: "%g", current.pricePerLesson))/节")
                Divider()
                row("购买时间", KBDate.ymd.string(from: current.boughtAt))
                Divider()
                row("有效期至", KBDate.ymd.string(from: current.expiry))
                Divider()
                row("总费用", "¥\(String(format: "%.2f", current.totalFee))")
            }
            .padding(.horizontal, 16)
        }
    }

    private func exportCourse() {
        if let url = MeView.writeFile(store.exportXLSX(courseID: current.id), name: current.name) {
            shareItem = MeView.ShareItem(url: url)
        }
    }

    private func row(_ l: String, _ v: String) -> some View {
        HStack {
            Text(l).font(.system(.subheadline)).foregroundStyle(KB.dim)
            Spacer()
            Text(v).font(.system(.subheadline, weight: .medium)).foregroundStyle(KB.text)
        }
        .padding(.vertical, 12)
    }

    private var templateCard: some View {
        let items = store.templates(for: current.id)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(icon: "calendar", title: "排课")
                if items.isEmpty {
                    Text("暂无排课").font(.system(.caption)).foregroundStyle(KB.dim)
                } else {
                    ForEach(items) { t in
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(t.orderedSlots) { s in
                                HStack(spacing: 10) {
                                    Text(s.dayName)
                                        .font(.system(.caption, weight: .medium)).foregroundStyle(KB.text)
                                    Text(s.timeText)
                                        .font(.system(.caption)).foregroundStyle(KB.accent)
                                    Spacer()
                                    Text("\(s.teacher.isEmpty ? "—" : s.teacher) · \(s.place.isEmpty ? "—" : s.place)")
                                        .font(.system(.caption)).foregroundStyle(KB.dim)
                                }
                            }
                        }
                        HStack {
                            Text("每次打卡扣 \(t.deduct) 课时")
                                .font(.system(.caption2)).foregroundStyle(KB.dim)
                            Spacer()
                            Button {
                                editingTemplate = t
                            } label: {
                                Image(systemName: "pencil").font(.system(.caption)).foregroundStyle(KB.accent)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("编辑排课")
                            Button {
                                deletingTemplate = t
                            } label: {
                                Image(systemName: "trash").font(.system(.caption)).foregroundStyle(KB.danger)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("删除排课")
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private var ledgerCard: some View {
        let items = Array(store.entries(current.id).prefix(6))
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(icon: "list.bullet.rectangle", title: "最近流水") {
                    NavigationLink("全部") { LedgerListView(courseID: current.id) }
                        .font(.system(.caption, weight: .medium))
                }
                if items.isEmpty {
                    EmptyHint(icon: "tray", title: "暂无记录")
                } else {
                    VStack(spacing: 8) {
                        ForEach(items) { e in LedgerRow(entry: e, showUndo: false) }
                    }
                }
            }
        }
    }
}

// MARK: - 续费

struct RenewSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let course: Course

    @State private var lessons = "24"
    @State private var price = ""
    @State private var note = "续费"

    var body: some View {
        NavigationStack {
            ZStack {
                KB.bg.ignoresSafeArea()
                VStack(spacing: 14) {
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            FieldRow(label: "新增课时", text: $lessons, placeholder: "24", keyboard: .numberPad)
                            Divider()
                            FieldRow(label: "本次单价", text: $price,
                                     placeholder: "留空沿用 ¥\(String(format: "%g", course.pricePerLesson))",
                                     keyboard: .decimalPad)
                            Divider()
                            FieldRow(label: "备注", text: $note, placeholder: "续费")
                        }
                        .padding(.horizontal, 16)
                    }
                    let n = Int(lessons) ?? 0
                    let p = Double(price) ?? course.pricePerLesson
                    HStack {
                        Text("本次支付：").font(.system(.subheadline)).foregroundStyle(KB.dim)
                        Text("¥\(String(format: "%.2f", Double(n) * p))")
                            .font(.system(.body, weight: .bold)).foregroundStyle(KB.accent)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    KBButton(title: "确认续费") {
                        guard n > 0 else { return }
                        store.charge(course.id, lessons: n, price: Double(price) ?? 0, note: note)
                        dismiss()
                    }
                    Spacer()
                }
                .padding(16)
            }
            .navigationTitle("续费")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
    }
}

// MARK: - 流水

struct LedgerRow: View {
    @EnvironmentObject var store: Store
    let entry: LedgerEntry
    var showUndo: Bool = true

    @State private var editing = false
    @State private var draft = ""
    @State private var editingSummary = false
    @State private var sumDraft = ""
    @State private var viewing: LedgerEntry?

    private func editSummary(_ s: String) {
        sumDraft = s
        editingSummary = true
    }

    var body: some View {
        let col = Color.course(store.course(entry.courseID)?.color ?? KBPalette.colors[0])
        return HStack(spacing: 0) {
            ColorRail(color: col)
            HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(store.course(entry.courseID)?.name ?? "课程")
                        .font(.system(.subheadline, weight: .medium)).foregroundStyle(KB.text)
                    // 类型徽章：扫一眼就知道是打卡 / 充值 / 请假
                    KBChip(text: entry.kind.label,
                           tint: entry.kind == .leave ? KB.warn
                               : (entry.delta > 0 ? KB.accent : col))
                }
                HStack(spacing: 4) {
                    Text(KBDate.mdhm.string(from: entry.date))
                        .font(.system(.caption2)).foregroundStyle(KB.dim)
                    if let who = entry.babyID, let b = store.baby(who),
                       (store.course(entry.courseID)?.babyIDs.count ?? 0) > 1 {
                        Text("· \(b.name)")
                            .font(.system(.caption2)).foregroundStyle(KB.accent.opacity(0.9))
                    }
                    if entry.note.isEmpty {
                        Text("加备注")
                            .font(.system(.caption2)).foregroundStyle(KB.accent.opacity(0.8))
                    } else {
                        Text(entry.note)
                            .font(.system(.caption2)).foregroundStyle(KB.dim)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    draft = entry.note
                    editing = true
                }
                if entry.kind == .consume {
                    HStack(spacing: 6) {
                        if let s = entry.summary, !s.isEmpty {
                            Text("小结：\(s)")
                                .font(.system(.caption2)).foregroundStyle(KB.text.opacity(0.75))
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { viewing = entry }
                            Button { editSummary(s) } label: {
                                Image(systemName: "square.and.pencil")
                                    .font(.system(.caption))
                                    .foregroundStyle(KB.accent)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text("加课后小结")
                                .font(.system(.caption2)).foregroundStyle(KB.accent.opacity(0.8))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { editSummary("") }
                        }
                    }
                }
            }
            Spacer()
            if entry.kind != .leave {
                Text("\(entry.delta > 0 ? "+" : "")\(entry.delta)节")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(entry.delta > 0 ? KB.accent : KB.danger)
            } else {
                KBChip(text: "请假", tint: KB.warn)
            }
            if showUndo {
                Button {
                    store.undo(entry)
                } label: {
                    Text("撤销").font(.system(.caption)).foregroundStyle(KB.danger)
                }
                .buttonStyle(.plain)
            }
            }
        }
        .padding(.vertical, 9)
        .padding(.leading, 9)
        .background(col.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .alert("备注", isPresented: $editing) {
            TextField("如：调课到周六", text: $draft)
            Button("取消", role: .cancel) {}
            Button("保存") { store.updateNote(entry, note: draft) }
        } message: {
            Text("\(store.course(entry.courseID)?.name ?? "课程") · \(KBDate.mdhm.string(from: entry.date))")
        }
        .alert("课后小结", isPresented: $editingSummary) {
            TextField("本节学了什么、表现如何", text: $sumDraft, axis: .vertical)
            Button("取消", role: .cancel) {}
            Button("保存") { store.updateSummary(entry, summary: sumDraft) }
        } message: {
            Text("\(store.course(entry.courseID)?.name ?? "课程") · \(KBDate.mdhm.string(from: entry.date))")
        }
        .sheet(item: $viewing) { e in
            NavigationStack {
                ZStack {
                    KB.bg.ignoresSafeArea()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("\(store.course(e.courseID)?.name ?? "课程") · \(KBDate.mdhm.string(from: e.date))")
                                .font(.system(.caption)).foregroundStyle(KB.dim)
                            Text(e.summary ?? "")
                                .font(.system(.subheadline)).foregroundStyle(KB.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Color.clear.frame(height: 20)
                        }
                        .padding(16)
                    }
                }
                .navigationTitle("课后小结")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { viewing = nil }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("编辑") {
                            let s = e.summary ?? ""
                            viewing = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                editSummary(s)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct LedgerListView: View {
    @EnvironmentObject var store: Store
    let courseID: UUID?
    @State private var filter: UUID?
    @State private var kind: RecordKind?
    @State private var query = ""

    private var items: [LedgerEntry] {
        var all = store.ledger
            .filter { courseID == nil || $0.courseID == courseID }
            .filter { filter == nil || $0.courseID == filter }
            .filter { kind == nil || $0.kind == kind }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            all = all.filter { e in
                e.note.localizedCaseInsensitiveContains(q)
                    || (e.summary ?? "").localizedCaseInsensitiveContains(q)
                    || (store.course(e.courseID)?.name.localizedCaseInsensitiveContains(q) ?? false)
            }
        }
        return all.sorted { $0.date > $1.date }
    }

    private var filterCourses: [Course] {
        store.courses(for: store.scope)
    }

    var body: some View {
        ZStack {
            KB.bg.ignoresSafeArea()
            VStack(spacing: 12) {
                if courseID == nil {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("全部", active: filter == nil) { filter = nil }
                            ForEach(filterCourses) { c in
                                chip(c.name, active: filter == c.id) { filter = c.id }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 8)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("全部类型", active: kind == nil) { kind = nil }
                        ForEach(RecordKind.allCases, id: \.self) { k in
                            chip(k.label, active: kind == k) { kind = k }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(.caption)).foregroundStyle(KB.dim)
                    TextField("搜备注／小结／课程", text: $query)
                        .font(.system(.subheadline))
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(.subheadline)).foregroundStyle(KB.dim)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(KB.card)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(KB.line, lineWidth: 1))
                .padding(.horizontal, 16)
                if items.isEmpty {
                    Spacer()
                    EmptyHint(icon: "tray", title: "暂无流水", message: "打卡或缴费后会出现在这里")
                    Spacer()
                } else {
                    ScrollView {
                        // LazyVStack：流水可能上千条，VStack 会一次性全建出来
                        LazyVStack(spacing: 8) {
                            ForEach(items) { e in
                                LedgerRow(entry: e)
                            }
                        }
                        .padding(.horizontal, 16)
                        Color.clear.frame(height: 30)
                    }
                }
            }
        }
        .navigationTitle("课时流水")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chip(_ t: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t)
                .font(.system(.caption, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? KB.onAccent : KB.text)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(active ? KB.accent : KB.card)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(active ? Color.clear : KB.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 数据分析

struct AnalyticsView: View {
    @EnvironmentObject var store: Store

    /// 统计范围：全部 / 本月
    @State private var monthOnly = false

    private var list: [Course] { store.courses(for: store.scope) }

    private var period: Date? { monthOnly ? Date() : nil }

    /// 顶部两个数字必须跟着「全部 / 本月」走，否则切了开关看不出任何变化
    private var totalSpent: Double {
        list.reduce(0) { $0 + store.spent($1.id, in: period) }
    }

    private var totalLessons: Int {
        list.reduce(0) { $0 + store.consumed($1.id, in: period) }
    }

    private var totalRemainValue: Double {
        // 共用年卡的课只算一次，否则同一张卡按课数重复计入
        var seen = Set<UUID>()
        var sum = 0.0
        for c in list {
            let pid = c.poolID ?? c.id
            guard seen.insert(pid).inserted else { continue }
            sum += store.remainingValue(c.id)
        }
        return sum
    }

    /// 当期各课程消耗（用于环形图）
    private var slices: [Slice] {
        list.map { Slice(id: $0.id.uuidString, name: $0.name, color: $0.color,
                         value: store.consumed($0.id, in: period)) }
            .filter { $0.value > 0 }
            .sorted { $0.value > $1.value }
    }

    private var sliceTotal: Int { slices.reduce(0) { $0 + $1.value } }

    /// 当期消课类型分布（一次遍历 ledger，按 kind 累加）
    private var kindSlices: [Slice] {
        var acc: [RecordKind: Int] = [:]
        for e in store.ledger where e.delta < 0 {
            if let p = period,
               !KBDate.cal.isDate(e.date, equalTo: p, toGranularity: .month) { continue }
            acc[e.kind, default: 0] += abs(e.delta)
        }
        return RecordKind.allCases.compactMap { k in
            guard let v = acc[k], v > 0 else { return nil }
            return Slice(id: k.label, name: k.label,
                         color: k == .consume ? KBPalette.colors[0] : KBPalette.colors[2],
                         value: v)
        }
    }

    struct Slice: Identifiable {
        /// 用稳定字符串做主键：原来消课类型用 UUID()，每次 body 求值都是全新身份，ForEach 全量重建
        let id: String
        let name: String
        let color: UInt32
        let value: Int
    }

    var body: some View {
        ZStack {
            KB.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(monthOnly ? "本月支出" : "累计支出")
                                .font(.system(.caption)).foregroundStyle(KB.dim)
                            Text("¥\(String(format: "%.2f", totalSpent))")
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .foregroundStyle(KB.text)
                            Text("\(monthOnly ? "本月已上" : "已上")课时：\(totalLessons) 节")
                                .font(.system(.caption)).foregroundStyle(KB.dim)
                        }
                    }

                    // 进度：全部 / 本月
                    Picker("", selection: $monthOnly) {
                        Text("全部").tag(false)
                        Text(monthLabel).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 2)

                    if !slices.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 14) {
                                SectionHeader(icon: "chart.pie.fill", title: "上课进度") {
                                    Text("共 \(sliceTotal) 节")
                                        .font(.system(.caption)).foregroundStyle(KB.dim)
                                }
                                DonutChart(slices: slices, total: sliceTotal)
                                VStack(spacing: 8) {
                                    ForEach(slices) { s in
                                        HStack(spacing: 8) {
                                            Circle().fill(Color.course(s.color))
                                                .frame(width: 9, height: 9)
                                            Text(s.name).font(.system(.caption)).foregroundStyle(KB.text)
                                            Spacer()
                                            Text("\(s.value)节")
                                                .font(.system(.caption, weight: .medium))
                                                .foregroundStyle(KB.text)
                                            Text(pct(s.value))
                                                .font(.system(.caption)).foregroundStyle(KB.dim)
                                                .frame(width: 46, alignment: .trailing)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !kindSlices.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionHeader(icon: "chart.bar.fill", title: "消课类型")
                                KindBar(slices: kindSlices)
                                HStack(spacing: 14) {
                                    ForEach(kindSlices) { s in
                                        HStack(spacing: 5) {
                                            Circle().fill(Color.course(s.color))
                                                .frame(width: 8, height: 8)
                                            Text("\(s.name) \(s.value)")
                                                .font(.system(.caption)).foregroundStyle(KB.dim)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionHeader(icon: "chart.bar.xaxis", title: "科目消耗统计")
                            if list.isEmpty {
                                EmptyHint(icon: "book.closed", title: "暂无课程")
                            } else {
                                ForEach(list) { c in
                                    let (used, sp) = store.usedAndSpent(c.id)
                                    let pid = c.poolID
                                    let pTotal = store.pool(of: c.id)?.total ?? c.total
                                    let pUsed = pid == nil ? used : store.poolConsumed(pid!)
                                    VStack(alignment: .leading, spacing: 7) {
                                        HStack {
                                            Circle().fill(Color.course(c.color))
                                                .frame(width: 9, height: 9)
                                            Text(c.name).font(.system(.subheadline, weight: .medium)).foregroundStyle(KB.text)
                                            Spacer()
                                            Text(pid == nil ? "\(used)/\(pTotal)节"
                                                 : "本课 \(used) 节 · 池 \(pUsed)/\(pTotal)节")
                                                .font(.system(.caption)).foregroundStyle(KB.dim)
                                        }
                                        KBProgress(value: pUsed, total: pTotal,
                                                   color: Color.course(c.color))
                                        HStack {
                                            Text("已花费：¥\(String(format: "%.2f", sp))")
                                                .font(.system(.caption)).foregroundStyle(KB.dim)
                                            Spacer()
                                            Text("剩余价值：¥\(String(format: "%.2f", store.remainingValue(c.id)))")
                                                .font(.system(.caption)).foregroundStyle(KB.dim)
                                        }
                                    }
                                    .padding(12)
                                    .background(Color.course(c.color).opacity(0.07))
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                                            .fill(Color.course(c.color)).frame(width: 3.5)
                                    }
                                }
                            }
                        }
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(icon: "tablecells", title: "课程明细")
                            ForEach(list) { c in
                                VStack(spacing: 0) {
                                    InfoRow(label: c.name, value: "剩余 \(store.remaining(c)) 节")
                                    Divider().padding(.vertical, 6)
                                    InfoRow(label: "单价", value: "¥\(String(format: "%g", c.pricePerLesson))")
                                    Divider().padding(.vertical, 6)
                                    InfoRow(label: "有效期至", value: KBDate.ymd.string(from: c.expiry),
                                            valueColor: c.expiry < Date() ? KB.danger : KB.text)
                                }
                            }
                            if list.isEmpty {
                                Text("暂无课程").font(.system(.caption)).foregroundStyle(KB.dim)
                            }
                        }
                    }

                    Card {
                        InfoRow(label: "剩余课时总价值",
                                value: "¥\(String(format: "%.2f", totalRemainValue))",
                                valueColor: KB.accent)
                    }

                    Color.clear.frame(height: 30)
                }
                .padding(16)
            }
        }
        .navigationTitle("数据分析")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var monthLabel: String {
        KBDate.monthOnly.string(from: Date())
    }

    private func pct(_ v: Int) -> String {
        guard sliceTotal > 0 else { return "0%" }
        return String(format: "%.0f%%", Double(v) / Double(sliceTotal) * 100)
    }
}

/// 环形占比图（Swift Charts，iOS 17 SectorMark）
struct DonutChart: View {
    let slices: [AnalyticsView.Slice]
    let total: Int

    var body: some View {
        ZStack {
            Chart(slices) { s in
                SectorMark(
                    angle: .value("课时", s.value),
                    innerRadius: .ratio(0.64),
                    angularInset: 1.5
                )
                .cornerRadius(4)
                .foregroundStyle(Color.course(s.color))
            }
            .frame(height: 180)
            VStack(spacing: 2) {
                Text("\(total)")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(KB.text)
                Text("总课时").font(.system(.caption2)).foregroundStyle(KB.dim)
            }
        }
    }
}

/// 横向堆叠条
struct KindBar: View {
    let slices: [AnalyticsView.Slice]

    var body: some View {
        GeometryReader { geo in
            let sum = max(1, slices.reduce(0) { $0 + $1.value })
            HStack(spacing: 2) {
                ForEach(slices) { s in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.course(s.color))
                        .frame(width: max(3, geo.size.width * CGFloat(s.value) / CGFloat(sum)))
                }
            }
        }
        .frame(height: 12)
    }
}
