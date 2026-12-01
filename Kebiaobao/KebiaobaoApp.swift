import SwiftUI
import UIKit

/// 外观偏好：跟随系统 / 强制浅色 / 强制深色
enum KBAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light:  return "浅色"
        case .dark:   return "深色"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}

@main
struct KebiaobaoApp: App {
    @StateObject private var store = Store()
    @AppStorage("kb.appearance") private var appearance = KBAppearance.system.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(KB.accent)
                .preferredColorScheme(KBAppearance(rawValue: appearance)?.scheme)
                .task {
                    // 不在首启时索取通知权限：用户可能还没建任何排课就弹系统框，
                    // 拒绝率高且 iOS 只给一次机会。授权入口放在「我的 → 排课提醒」
                    // 和排课编辑里第一次把「提前提醒」调成非零时。
                    // 这里只在已经授权时静默重建一遍（sync 内部会检查授权状态）。
                    KBReminder.sync(templates: store.templates, courses: store.courses)
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @Environment(\.colorScheme) private var scheme
    @State private var tab = 0
    /// 提醒重建的防抖句柄
    @State private var resyncWork: DispatchWorkItem?

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("首页", systemImage: "house.fill") }
                .tag(0)

            ScheduleView()
                .tabItem { Label("课表", systemImage: "calendar") }
                .tag(1)

            MeView()
                .tabItem { Label("我的", systemImage: "person.fill") }
                .tag(2)
        }
        .onAppear { applyTabBar() }
        // scheme 变化时重建 tab bar 外观
        .onChange(of: scheme) { _, _ in applyTabBar() }
        // 排课／课程变动后重建提醒（防抖 1s：数组每次改动都全量重建通知太浪费）
        .onChange(of: store.templates) { _, _ in resyncReminders() }
        .onChange(of: store.courses) { _, _ in resyncReminders() }
        // 写盘失败常驻提示：数据只存在内存里，必须让用户知道
        .safeAreaInset(edge: .top, spacing: 0) {
            if store.saveFailed {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(.footnote, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("数据未能保存")
                            .font(.system(.caption, weight: .semibold))
                        Text("可能是存储空间不足，改动只在内存里。请清理空间后重试。")
                            .font(.system(.caption2))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    Button("重试") { store.retrySave() }
                        .font(.system(.caption, weight: .semibold))
                        .buttonStyle(.plain)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(KB.onAccent.opacity(0.18))
                        .clipShape(Capsule())
                }
                .foregroundStyle(KB.onAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .background(KB.danger)
            }
        }
    }

    private func resyncReminders() {
        resyncWork?.cancel()
        let work = DispatchWorkItem { KBReminder.sync(templates: store.templates, courses: store.courses) }
        resyncWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func applyTabBar() {
        let dark = scheme == .dark
        let ap = UITabBarAppearance()
        ap.configureWithOpaqueBackground()
        ap.backgroundColor = dark ? UIColor(hex: 0x1C1C1E) : .white
        ap.shadowColor = dark ? UIColor(hex: 0x2C2C2E) : UIColor(hex: 0xECECEF)
        UITabBar.appearance().standardAppearance = ap
        UITabBar.appearance().scrollEdgeAppearance = ap
    }
}
