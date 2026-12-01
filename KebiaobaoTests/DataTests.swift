import XCTest
@testable import Kebiaobao

/// 回归测试：覆盖手写 XLSX / ZIP 的往返、打卡判重键、共用年卡分账、
/// 农历算法的锚点日期，以及旧快照的向后兼容。
///
/// 这些是最容易「静默出错」的地方 —— XLSX/ZIP 是手写的二进制/XML，
/// 坏掉不会崩，只会让用户导出的文件打不开或导入时丢数据。
final class DataTests: XCTestCase {

    private var tmp: URL!

    override func setUpWithError() throws {
        tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kb-data-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        Store.overrideDir = tmp
    }

    override func tearDownWithError() throws {
        Store.overrideDir = nil
        try? FileManager.default.removeItem(at: tmp)
    }

    // MARK: - 夹具

    private func makeStore() -> Store { Store() }

    @discardableResult
    private func addBaby(_ s: Store, _ name: String = "小明") -> UUID {
        let b = Baby(name: name, birthday: nil)
        s.babies = [b]
        s.currentBabyID = b.id
        return b.id
    }

    @discardableResult
    private func addCourse(_ s: Store, baby: UUID, total: Int = 10,
                           expiry: Date = Date().addingTimeInterval(86400 * 30)) -> UUID {
        let c = Course(babyIDs: [baby], name: "钢琴", tag: "常规",
                       total: total, pricePerLesson: 200, expiry: expiry)
        s.courses = [c]
        return c.id
    }

    private func template(_ course: UUID, baby: UUID?, hour: Int) -> LessonTemplate {
        LessonTemplate(courseID: course, weekdays: [2], hour: hour, minute: 0,
                       place: "", teacher: "", deduct: 1, remindMinutes: 0, babyID: baby)
    }

    // MARK: - ZIP 往返

    func testZipRoundTrip() {
        let files: [(String, Data)] = [
            ("a.xml", Data("hello".utf8)),
            ("中文/名字.txt", Data("世界".utf8)),
            ("empty", Data()),
        ]
        let z = zip(files)
        guard let back = unzip(z) else { return XCTFail("unzip 返回 nil") }
        XCTAssertEqual(back["a.xml"], Data("hello".utf8))
        XCTAssertEqual(back["中文/名字.txt"], Data("世界".utf8), "中文文件名应原样还原")
        XCTAssertEqual(back["empty"], Data(), "空文件应还原为空而非丢失")
        XCTAssertEqual(back.count, 3)
    }

    /// 大文件走 deflate，小文件回退 store，两条路径都要能读回来
    func testZipRoundTripLargePayload() {
        let payload = Data(String(repeating: "课表宝", count: 4000).utf8)
        guard let back = unzip(zip([("big.txt", payload)])), let got = back["big.txt"] else {
            return XCTFail("大文件往返失败")
        }
        XCTAssertEqual(got.count, payload.count)
        XCTAssertEqual(got, payload)
    }

    // MARK: - XLSX 往返

    func testXLSXRoundTrip() {
        let sheets = [
            XLSX.Sheet(name: "宝贝", rows: [
                ["ID", "姓名"],
                ["1111", "小明"],
                ["2222", "小红 & 小刚"],
            ]),
            XLSX.Sheet(name: "流水", rows: [
                ["日期", "类型", "课时"],
                ["2026-03-01 10:00", "打卡", "-1"],
            ]),
        ]
        let back = XLSX.parse(XLSX.build(sheets))
        XCTAssertEqual(back.count, 2)
        XCTAssertEqual(back[0].name, "宝贝")
        XCTAssertEqual(back[0].rows[1][1], "小明")
        // XML 转义往返（& < > " '）
        XCTAssertEqual(back[0].rows[2][1], "小红 & 小刚")
        XCTAssertEqual(back[1].name, "流水")
        XCTAssertEqual(back[1].rows[1][2], "-1")
    }

    /// Excel 表名限制：≤31 字符且不含 []:*?/\
    func testSafeSheetName() {
        let s = Store.safeSheet(String(repeating: "钢", count: 40))
        XCTAssertEqual(s.count, 31)
        XCTAssertEqual(Store.safeSheet("a/b:c*d?e[f]g\\h"), "a／b：c＊d？e（f）g＼h")
        XCTAssertEqual(Store.safeSheet(""), "课程")
    }

    /// 导出 → 导入走一遍，宝贝/课程/排课/流水都要能对上
    func testExportImportRoundTrip() throws {
        let s = makeStore()
        let b = addBaby(s)
        let c = addCourse(s, baby: b, total: 10)
        s.templates = [template(c, baby: b, hour: 16)]
        XCTAssertEqual(s.checkIn(s.templates[0], on: Date()), .ok)

        let preview = try s.parseXLSX(s.exportXLSX())
        XCTAssertEqual(preview.babyCount, 1)
        XCTAssertEqual(preview.courseCount, 1)
        XCTAssertEqual(preview.templateCount, 1)
        XCTAssertEqual(preview.ledgerCount, 1)
        XCTAssertTrue(preview.skipped.isEmpty, "不该有被跳过的行")
    }

    // MARK: - 同日重复打卡

    /// 一天不会排两节同门课，所以判重键就是「课程 + 宝宝 + 同一天」。
    /// 这也顺带挡住「不小心重复建了一条排课、结果同一节课被扣两次课时」。
    func testSameCourseSameDayBlockedEvenWithTwoTemplates() {
        let s = makeStore()
        let b = addBaby(s)
        let c = addCourse(s, baby: b, total: 10)
        let morning = template(c, baby: b, hour: 10)
        let afternoon = template(c, baby: b, hour: 16)
        s.templates = [morning, afternoon]

        XCTAssertEqual(s.checkIn(morning, on: Date()), .ok)
        // 同门课同一天的第二条排课不能重复扣课时
        XCTAssertEqual(s.checkIn(afternoon, on: Date()), .duplicate)
        XCTAssertEqual(s.consumed(c), 1)
        XCTAssertEqual(s.remaining(s.course(c)!), 9)
        XCTAssertEqual(s.ledger.count, 1)
    }

    /// 手动记账与排课打卡共用同一套判重规则
    func testManualConsumeStillDeduplicated() {
        let s = makeStore()
        let b = addBaby(s)
        let c = addCourse(s, baby: b)
        XCTAssertEqual(s.recordManual(.consume, courseID: c, lessons: 1, date: Date(),
                                      note: "", price: 0, babyID: b), .ok)
        XCTAssertEqual(s.recordManual(.consume, courseID: c, lessons: 1, date: Date(),
                                      note: "", price: 0, babyID: b), .duplicate)
    }

    // MARK: - 共用年卡分账

    func testSharedPoolSplitByBaby() {
        let s = makeStore()
        let elder = Baby(name: "哥哥", birthday: nil)
        let younger = Baby(name: "妹妹", birthday: nil)
        s.babies = [elder, younger]
        s.currentBabyID = elder.id

        let expiry = Date().addingTimeInterval(86400 * 365)
        let pool = Course(babyIDs: [elder.id, younger.id], name: "年卡", tag: "",
                          total: 40, pricePerLesson: 100, expiry: expiry, isPool: true)
        let piano = Course(babyIDs: [elder.id, younger.id], name: "钢琴", tag: "",
                           total: 0, pricePerLesson: 100, expiry: expiry, poolID: pool.id)
        s.courses = [pool, piano]

        XCTAssertEqual(s.recordManual(.consume, courseID: piano.id, lessons: 1, date: Date(),
                                      note: "", price: 0, babyID: elder.id), .ok)
        XCTAssertEqual(s.recordManual(.consume, courseID: piano.id, lessons: 1, date: Date(),
                                      note: "", price: 0, babyID: younger.id), .ok)

        // 池内两节都要扣，但按归属人各算 1 节
        XCTAssertEqual(s.poolConsumed(pool.id), 2)
        XCTAssertEqual(s.poolRemaining(pool.id), 38)
        XCTAssertEqual(s.monthConsumed(elder.id), 1)
        XCTAssertEqual(s.monthConsumed(younger.id), 1)
        // 挂在池上的课看池余额，不是看自己的 total
        XCTAssertEqual(s.remaining(piano), 38)
        // 两张课共用一张卡，剩余课时合计只算一次
        XCTAssertEqual(s.totalRemaining(babyID: elder.id), 38)
    }

    /// 剩余课时不会为负：把总课时改到比已上更小时也应显示 0
    func testRemainingNeverNegative() {
        let s = makeStore()
        let b = addBaby(s)
        let c = addCourse(s, baby: b, total: 10)
        for i in 0..<3 {
            _ = s.recordManual(.consume, courseID: c, lessons: 1,
                               date: Date().addingTimeInterval(Double(i) * 86400),
                               note: "", price: 0, babyID: b)
        }
        XCTAssertEqual(s.consumed(c), 3)
        // 把总课时改小到 1（编辑课程里允许，且不产生流水）
        if let i = s.courses.firstIndex(where: { $0.id == c }) { s.courses[i].total = 1 }
        XCTAssertEqual(s.remaining(s.course(c)!), 0)
    }

    // MARK: - 农历锚点

    /// 位表抄错一位就会让好几年错位，但平时看不出来，所以固定几个锚点。
    func testLunarAnchors() {
        func check(_ y: Int, _ m: Int, _ d: Int, _ em: Int, _ ed: Int, _ eleap: Bool) {
            guard let r = Lunar.date(y, m, d) else {
                return XCTFail("\(y)-\(m)-\(d) 解析失败")
            }
            XCTAssertEqual(r.month, em, "\(y)-\(m)-\(d) 月")
            XCTAssertEqual(r.day, ed, "\(y)-\(m)-\(d) 日")
            XCTAssertEqual(r.leap, eleap, "\(y)-\(m)-\(d) 闰月")
        }
        check(2026, 2, 17, 1, 1, false)     // 2026 春节（正月初一）
        check(2026, 9, 25, 8, 15, false)    // 2026 中秋（八月十五）
        check(2025, 7, 25, 6, 1, true)      // 2025 闰六月初一
        check(2025, 8, 23, 7, 1, false)     // 闰六月之后的七月初一
        check(2024, 2, 10, 1, 1, false)     // 2024 春节
        check(2027, 2, 6, 1, 1, false)      // 2027 春节
        // 越界年份要安全返回 nil，不能崩
        XCTAssertNil(Lunar.date(1899, 6, 1))
        XCTAssertNil(Lunar.date(2101, 6, 1))
    }

    // MARK: - 旧快照向后兼容

    /// 老版本的 JSON 没有 summary / unitPrice / moves / slots 等后加字段，
    /// 手写 `init(from:)` 的意义就在这里，必须有测试守着。
    func testLegacySnapshotStillDecodes() throws {
        let json = """
        {
          "babies": [
            {"id": "11111111-1111-1111-1111-111111111111", "name": "小明"}
          ],
          "courses": [
            {
              "id": "22222222-2222-2222-2222-222222222222",
              "babyID": "11111111-1111-1111-1111-111111111111",
              "name": "钢琴",
              "total": 10,
              "pricePerLesson": 200,
              "expiry": "2027-01-01T00:00:00Z"
            }
          ],
          "templates": [
            {
              "id": "44444444-4444-4444-4444-444444444444",
              "courseID": "22222222-2222-2222-2222-222222222222",
              "weekdays": [2],
              "hour": 16,
              "minute": 0,
              "place": "少年宫",
              "teacher": "王老师",
              "deduct": 1
            }
          ],
          "ledger": [
            {
              "id": "33333333-3333-3333-3333-333333333333",
              "courseID": "22222222-2222-2222-2222-222222222222",
              "date": "2026-03-01T10:00:00Z",
              "delta": -1,
              "kind": "consume",
              "note": "正常上课"
            }
          ],
          "currentBabyID": "11111111-1111-1111-1111-111111111111"
        }
        """
        try Data(json.utf8).write(to: tmp.appendingPathComponent("kebiaobao.json"))

        let s = Store()
        XCTAssertFalse(s.loadFailed, "旧格式必须能解码，不能落到「拒绝写盘」状态")
        XCTAssertEqual(s.babies.count, 1)
        // 旧的单值 babyID 要迁移成数组
        XCTAssertEqual(s.courses.first?.babyIDs.count, 1)
        XCTAssertEqual(s.courses.first?.tag, "", "缺 tag 应降级为空串")
        XCTAssertEqual(s.templates.first?.remindMinutes, 30, "缺 remindMinutes 用默认值")
        XCTAssertTrue(s.templates.first?.slots.isEmpty ?? false)
        XCTAssertNil(s.ledger.first?.summary)
        XCTAssertTrue(s.moves.isEmpty, "缺 moves 应降级为空数组")
        XCTAssertEqual(s.consumed(s.courses[0].id), 1)
    }
}
