# Una

网易云音乐去广告与界面美化插件（iOS 越狱 tweak）。

## 功能

- **A 去广告**：拦截开屏、横幅、信息流广告（网易云自家 + 广点通 GDT + 穿山甲 BU）
- **B 界面美化**：刷新头 / tab 头圆角阴影卡片样式
- **C 页面定制**：每日推荐页、我的页 VIP 卡片样式

## 编译

Dylix 本机构建，Theos/Logos 语法（`Tweak.xm`）。

- SDK：iOS 26.0
- 最低部署：iOS 17.0
- 架构：arm64
- 依赖：mobilesubstrate

## 开关

`Tweak.xm` 顶部常量，改完重新编译：

| 常量 | 作用 |
|---|---|
| `kAdBlockEnabled` | A 去广告总开关 |
| `kAppearanceEnabled` | B 界面美化开关 |
| `kCustomizeEnabled` | C 页面定制开关 |
| `kLogEnabled` | 观察日志（真机排查时改 YES） |

## 说明

- Hook 目标类名来自对网易云音乐二进制静态分析的观察线索，真机版本不同可能导致部分类缺失（运行时自动跳过，不崩溃）。
- 美化逻辑仅 hook 类自身实现 `layoutSubviews` 的类，避免影响基类行为。
- 去广告采用「枚举 show/display/present 方法并拦截 void/整型返回」的通用策略，保留其他方法契约。

## 免责声明

本项目仅用于学习与研究 Objective-C Runtime / Logos Hook 技术。使用本项目造成的任何后果由使用者自行承担。

## License

MIT

## 源码来源

网易云原版来自 `Una159/Una` 提交 `53ce710`。
`experimental/NaiWa/` 是来自 `naiwa-reconstruction` 的独立重建原型，不替代原版；该原型的宿主钩子与真机功能尚未验证。
