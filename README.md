# 课时宝 Kebiaobao

iOS 课时打卡 / 排课管理 App。原生 SwiftUI，本地存储，无需账号。
本仓库通过 GitHub Actions 构建 **未签名 IPA**，自行签名安装。

## 功能

| 模块 | 说明 |
|---|---|
| 首页 | 宝贝切换、在读课程 / 本月课时、近 3 天课程、一键扣课时 / 请假 |
| 课表 | 月历视图，有课日期打点；点日期看当天排课 |
| 我的 | 宝贝档案、课程管理、课时流水、数据分析 |
| 课程 | 名称 / 标签 / 总课时 / 单价 / 有效期；进度条；续费 |
| 排课 | 按星期多选 + 时间 + 地点 + 老师 + 每次划扣课时 + 提前提醒 |
| 调课 | 单节挪到别的日期／时间，原日期不再显示，可随时撤销 |
| 流水 | 每笔充值 / 扣课记录，可撤销 |
| 分析 | 累计支出、已上课时、按科目消耗、剩余价值（可切「本月」口径） |
| 备份 | 数据文件在「文件」App 可见，支持导出 / 导入 Excel |

## 构建

推送到 `main` 或手动触发 `Build unsigned IPA` workflow。
产物：Artifacts → `Kebiaobao-unsigned-ipa` → `Kebiaobao-unsigned.ipa`

本地构建（需 macOS + Xcode 15+）：

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project Kebiaobao.xcodeproj -scheme Kebiaobao \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/Kebiaobao.app Payload/
zip -qry Kebiaobao-unsigned.ipa Payload
```

## 自签安装

未签名 IPA 需要本机签名后安装：

- **Sideloadly**（Win/macOS）：拖入 IPA，填 Apple ID，Start。免费账号 7 天有效、最多 3 个 App。
- **AltStore / SideStore**（iPhone 上装）：自签 + 自动续签。
- **TrollStore**：iOS 14.0–16.6.1 / 17.0 特定版本免签直装。
- **企业证书 / 个人开发者证书**：用 iOS App Signer 重签后安装。

免费 Apple ID 签名需要开启「设置 → 隐私与安全性 → 开发者模式」。

## 数据与维护

App **运行期不发起任何网络请求**，法定节假日／调休、农历、节气全部是打包进 bundle 的本地数据：

| 数据 | 文件 | 覆盖范围 |
|---|---|---|
| 法定节假日 / 调休 | `Kebiaobao/Resources/holidays.json` | 2024–2027 |
| 二十四节气 | `Kebiaobao/Resources/solarterms.txt` | 1900–2100 |
| 农历 | `Kebiaobao/Lunar.swift` 内的位表 | 1900–2100 |

**每年 11 月需要手动做一次**（国务院一般在此时公布次年安排）：

```sh
python3 tools/update_holidays.py 2027 2028   # 显式指定要刷的年份
git commit -am "data: 更新 2027/2028 节假日" && git push
```

不补的后果不是「少标几天」：数据未覆盖的年份会退化成只认单日节日（元旦／五一／国庆三天／春节初一至初三／端午／中秋／清明当天），**完全不知道调休补班日**，课表和日历会把假期排成上课。数据过期时 App 会在「我的」页顶部显示提示条。

## 已知限制

- 未签名 IPA 不含任何 provisioning profile，必须自行签名才能安装。
- 使用**免费** Apple ID 签名时，iCloud / Push 等能力不可用，本 App 仅用本地通知，不受影响。
- 数据存本地沙盒，换机请先用「导出 Excel」备份再在新机导入。
- 排课提醒走按星期重复的本地通知，**无法跳过节假日**（节假日当天的提醒仍会响）。
- iOS 对单个 App 的待发通知上限是 64 条；排课模板 × 每周天数超限时，超出的部分不会生效，App 会在授权时提示。
- 手动记账没有「排课」概念，同一天同课程同宝宝仍只允许记一笔；一天要上两节请用课表里的「打卡」（那里按每节课判重）。

## 许可

[MIT](LICENSE)
