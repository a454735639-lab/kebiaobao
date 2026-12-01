import SwiftUI

// MARK: - 课程管理（可编辑）

struct CourseManageView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Course?
    @State private var adding = false
    @State private var showArchived = false
    @State private var showPools = false

    private var archived: [Course] { store.archivedCourses() }
    private var pools: [Course] { store.courses.filter { !$0.archived && $0.isPool } }

    private func poolRow(_ p: Course) -> some View {
        let left = store.poolRemaining(p.id)
        let attached = store.courses.filter { $0.poolID == p.id && !$0.archived }
        return Card {
            HStack(spacing: 12) {
                IconBadge(icon: "creditcard.fill", size: 34)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(p.name).font(.system(.subheadline, weight: .semibold)).foregroundStyle(KB.text)
                        KBChip(text: "年卡", solid: true)
                    }
                    Text("\(store.babyNames(p.babyIDs)) · 共 \(p.total) 节 · 池内剩 \(left) 节")
                        .font(.system(.caption2)).foregroundStyle(KB.dim)
                    Text(attached.isEmpty ? "还没挂课程"
                         : "已挂 \(attached.count) 门课：\(attached.map(\.name).joined(separator: "、"))")
                        .font(.system(.caption2)).foregroundStyle(KB.dim)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(.caption)).foregroundStyle(KB.dim)
            }
        }
    }

    var body: some View {
        ZStack {
            KB.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 10) {
                    if store.courses.isEmpty {
                        Card {
                            EmptyHint(icon: "book.closed", title: "还没有课程",
                                      message: "点下面的「新增课程」开始记录")
                        }
                    }
                    ForEach(store.courses.filter { !$0.archived && !$0.isPool }) { c in
                        Button { editing = c } label: { row(c) }
                            .buttonStyle(.plain)
                    }
                    KBButton(title: "新增课程", icon: "plus") { adding = true }

                    // 年卡（课时池）：一张卡供多门课多宝宝共用
                    if !pools.isEmpty {
                        SectionHeader(icon: "creditcard.fill",
                                      title: "年卡 · 课时池（\(pools.count)）") {
                            Button(showPools ? "收起" : "展开") { showPools.toggle() }
                                .font(.system(.caption, weight: .medium))
                                .foregroundStyle(KB.accent)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(KB.accentSoft)
                                .clipShape(Capsule())
                        }
                        .padding(.top, 8)
                        if showPools {
                            ForEach(pools) { p in
                                Button { editing = p } label: { poolRow(p) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }

                    if !archived.isEmpty {
                        SectionHeader(icon: "archivebox.fill",
                                      title: "已结课（\(archived.count)）") {
                            Button(showArchived ? "收起" : "展开") { showArchived.toggle() }
                                .font(.system(.caption, weight: .medium))
                                .foregroundStyle(KB.accent)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(KB.accentSoft)
                                .clipShape(Capsule())
                        }
                        .padding(.top, 8)
                        if showArchived {
                            ForEach(archived) { c in
                                let col = Color.course(c.color)
                                HStack(spacing: 0) {
                                    ColorRail(color: col.opacity(0.5))
                                    Card {
                                        HStack(spacing: 12) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(c.name)
                                                    .font(.system(.subheadline, weight: .semibold))
                                                    .foregroundStyle(KB.dim)
                                                Text("已上 \(store.consumed(c.id))/\(c.total) 节 · 流水保留")
                                                    .font(.system(.caption2)).foregroundStyle(KB.dim)
                                            }
                                            Spacer()
                                            Button {
                                                store.setArchived(c.id, false)
                                            } label: {
                                                Text("恢复").font(.system(.caption)).foregroundStyle(KB.accent)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Color.clear.frame(height: 20)
                }
                .padding(16)
            }
        }
        .navigationTitle("课程管理")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { c in CourseEditorView(course: c) }
        .sheet(isPresented: $adding) { CourseEditorView(course: nil) }
    }

    private func row(_ c: Course) -> some View {
        let used = store.consumed(c.id)
        // 挂年卡的课：显示池子余额，而不是本课已上数
        let left = store.remaining(c)
        let poolName = c.poolID.flatMap { store.course($0)?.name }
        let col = Color.course(c.color)
        return Card {
            HStack(spacing: 12) {
                IconBadge(icon: "book.closed.fill", tint: col, size: 34)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(c.name).font(.system(.subheadline, weight: .semibold)).foregroundStyle(KB.text)
                        if !c.tag.isEmpty { KBChip(text: c.tag, tint: col) }
                    }
                    if let pn = poolName {
                        Text("\(store.babyNames(c.babyIDs)) · 共用「\(pn)」 · 池内剩 \(left) 节")
                            .font(.system(.caption2)).foregroundStyle(KB.dim)
                    } else {
                        Text("\(store.babyNames(c.babyIDs)) · 已上 \(used)/\(c.total) 节 · 剩余 \(left)")
                            .font(.system(.caption2)).foregroundStyle(KB.dim)
                    }
                    Text("购买 \(KBDate.ymd.string(from: c.boughtAt)) · 到期 \(KBDate.ymd.string(from: c.expiry))")
                        .font(.system(.caption2)).foregroundStyle(KB.dim)
                }
                Spacer()
                Image(systemName: "pencil")
                    .font(.system(.caption)).foregroundStyle(KB.accent)
            }
        }
    }
}

// MARK: - 宝贝管理（列表 + 新增合并）

struct BabyManageView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Baby?
    @State private var adding = false

    var body: some View {
        ZStack {
            KB.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 10) {
                    if store.babies.isEmpty {
                        Text("还没有宝贝档案")
                            .font(.system(.caption)).foregroundStyle(KB.dim)
                            .padding(.vertical, 24)
                    }
                    ForEach(store.babies) { b in
                        row(b)
                    }
                    KBButton(title: "添加宝贝", icon: "person.badge.plus") { adding = true }
                    Color.clear.frame(height: 20)
                }
                .padding(16)
            }
        }
        .navigationTitle("宝贝管理")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { b in BabyEditorView(baby: b) }
        .sheet(isPresented: $adding) { BabyEditorView(baby: nil) }
    }

    private func row(_ b: Baby) -> some View {
        let current = !store.allBabies && b.id == store.currentBabyID
        let n = store.courses(for: b.id).count
        return Card {
            HStack(spacing: 12) {
                Button {
                    // 只改 currentBabyID 而 allBabies 仍为 true 的话，界面还是「全部宝贝」，
                    // 点了看不出任何反应
                    store.allBabies = false
                    store.currentBabyID = b.id
                    store.save()
                } label: {
                    Image(systemName: current ? "checkmark.circle.fill" : "circle")
                        .font(.system(.title3))
                        .foregroundStyle(current ? KB.accent : KB.line)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(b.name).font(.system(.subheadline, weight: .semibold)).foregroundStyle(KB.text)
                        if current { KBChip(text: "当前", solid: true) }
                    }
                    Text(b.birthday.map { "生日 \(KBDate.cnFull.string(from: $0)) · \(n) 门课程" }
                         ?? "\(n) 门课程")
                        .font(.system(.caption2)).foregroundStyle(KB.dim)
                }
                Spacer()
                Button { editing = b } label: {
                    Image(systemName: "pencil")
                        .font(.system(.caption)).foregroundStyle(KB.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑 \(b.name)")
            }
        }
    }
}
