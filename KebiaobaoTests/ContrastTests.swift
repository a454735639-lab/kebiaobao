import XCTest
import UIKit
@testable import Kebiaobao

/// 玻璃质感的安全底线：半透明不能靠手感调，得按最坏情况反算。
/// 这里把「压在最亮背景（纯白）/ 最暗背景（纯黑）」两种极端都算一遍，
/// 正文对比度必须 ≥ 4.5:1（WCAG AA）。改 KBTint 的 alpha 必须让这里继续过。
final class ContrastTests: XCTestCase {

    func testGlassFloorKeepsTextReadableOnWorstBackdrop() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let glass = KBTint.glass(style)
            let text = KBTint.text(style)
            let name = style == .dark ? "深色" : "浅色"
            for bg in [KBTint.white, KBTint.black] {
                let composed = glass.over(bg)
                let ratio = composed.contrast(with: text)
                XCTAssertGreaterThanOrEqual(
                    ratio, 4.5,
                    "\(name)玻璃压在 \(bg == .white ? "纯白" : "纯黑") 背景上，"
                    + "对比度只有 \(String(format: "%.2f", ratio)):1，正文会糊"
                )
            }
        }
    }

    /// 玻璃底色必须足够不透明：alpha 太低时最坏情况必然跌破 AA。
    /// 这条防止有人「为了让玻璃更透」随手调小数值。
    func testGlassFloorAlphaStaysAboveSafeMinimum() {
        XCTAssertGreaterThanOrEqual(KBTint.glassLight.a, 0.55,
                                    "浅色玻璃 alpha 低于 0.55 时，压纯黑底会跌破 4.5:1")
        XCTAssertGreaterThanOrEqual(KBTint.glassDark.a, 0.72,
                                    "深色玻璃 alpha 低于 0.72 时，压纯白底会跌破 4.5:1")
    }

    /// 回归：金额不能用 %g 格式化（大额会渲染成 1.8624e+06）
    func testMoneyNeverUsesScientificNotation() {
        XCTAssertEqual(KB.money(1862400), "1862400.00")
        XCTAssertEqual(KB.money(11760.5), "11760.50")
        XCTAssertFalse(KB.money(1_000_000).lowercased().contains("e"))
        XCTAssertEqual(KB.price(280), "280")
        XCTAssertEqual(KB.price(312.6), "312.60")
    }
}
