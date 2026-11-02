import SwiftUI

/// 调课目标：哪一节排课、从哪天调走
struct MoveTarget: Identifiable, Hashable {
    let template: LessonTemplate
    let date: Date

    var id: String { "\(template.id)-\(Int(date.timeIntervalSince1970))" }
}

/// 调课：把某天的这节课挪到另一天 / 另一个时间。
/// 只影响那一天，不改每周排课模板。
struct MoveLessonView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let target: MoveTarget
    var onDone: () -> Void = {}

    @State private var toDate: Date
    @State private var toTime: Date
    @State private var note = ""
    @FocusState private var focus: Bool

    init(target: MoveTarget, onDone: @escaping () -> Void = {}) {
        self.target = target
        self.onDone = onDone
        // 默认调到一周后的同一时间
        let nextWeek = KBDate.cal.date(byAdding: .day, value: 7, to: target.date) ?? target.date
        _toDate = State(initialValue: KBDate.day(nextWeek))
        let wd = KBDate.cal.component(.weekday, from: target.date)
        let s = target.template.slot(for: wd)
        _toTime = State(initialValue: KBDate.cal.date(
            from: DateComponents(hour: s.hour, minute: s.minute)) ?? Date())
    }

    private var fromSlot: DaySlot {
        target.template.slot(for: KBDate.cal.component(.weekday, from: target.date))
    }

    private var courseName: String {
        store.course(target.template.courseID)?.name ?? "课程"
    }

    private var col: Color {
        Color.course(store.course(target.template.courseID)?.color ?? KBPalette.colors[0])
    }

    private var newHour: Int { KBDate.cal.component(.hour, from: toTime) }
    private var newMinute: Int { KBDate.cal.component(.minute, from: toTime) }

    private var sameAsBefore: Bool {
        KBDate.isSameDay(toDate, target.date)
            && newHour == fromSlot.hour && newMinute == fromSlot.minute
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KB.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 14) {
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionHeader(icon: "arrow.left.arrow.right",
                                              title: "调课", tint: col)
                                Text("\(courseName) · \(KBDate.ymd.string(from: target.date)) \(fromSlot.timeText)")
                                    .font(.system(.subheadline, weight: .medium))
                                    .foregroundStyle(KB.text)
                                Text("只调整这一节，每周排课模板不变。")
                                    .font(.system(.caption))
                                    .foregroundStyle(KB.dim)
                            }
                        }

                        Card(padding: 0) {
                            VStack(spacing: 0) {
                                DatePicker("调到哪天", selection: $toDate,
                                           in: KBDate.day(Date())...,
                                           displayedComponents: .date)
                                    .font(.system(.subheadline))
                                    .padding(.vertical, 10)
                                Divider()
                                DatePicker("几点", selection: $toTime,
                                           displayedComponents: .hourAndMinute)
                                    .font(.system(.subheadline))
                                    .padding(.vertical, 10)
                            }
                            .padding(.horizontal, 16)
                        }

                        Card(padding: 0) {
                            HStack {
                                Text("备注")
                                    .font(.system(.subheadline))
                                    .foregroundStyle(KB.text)
                                Spacer()
                                TextField("如：老师临时有事", text: $note)
                                    .font(.system(.subheadline))
                                    .multilineTextAlignment(.trailing)
                                    .submitLabel(.done)
                                    .focused($focus)
                                    .onSubmit { focus = false }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }

                        if sameAsBefore {
                            Text("跟原来一样，换个时间再试")
                                .font(.system(.caption))
                                .foregroundStyle(KB.warn)
                        }

                        KBButton(title: "确认调课", icon: "checkmark", tint: col) {
                            focus = false
                            store.moveLesson(templateID: target.template.id,
                                             from: target.date,
                                             to: toDate,
                                             hour: newHour,
                                             minute: newMinute,
                                             note: note)
                            onDone()
                            dismiss()
                        }
                        .disabled(sameAsBefore)
                        .opacity(sameAsBefore ? 0.5 : 1)

                        Text("调课后，原日期不再显示这节课，新日期会出现一节带「调课」标记的课。可随时撤销。")
                            .font(.system(.caption2))
                            .foregroundStyle(KB.dim)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Color.clear.frame(height: 20)
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("调课")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}