# Compatibility Matrix

NCMEnhance 将“能编译”和“可兼容”分开记录。只有经过对应设备日志与功能回归的组合才标记为 Verified。

## 状态定义

| 状态 | 含义 |
| --- | --- |
| Detected | 已识别宿主类、方法或运行环境 |
| Compatible | 兼容层具备对应实现 |
| Tested | 已进行实际运行测试 |
| Verified | 关键功能完成真机验证 |
| Degraded | 可运行，但部分能力降级 |
| Unsupported | 明确不支持 |

## 当前矩阵

| 网易云音乐 | iOS | 设备 | 状态 | 依据 |
| --- | --- | --- | --- | --- |
| 9.6.43 (7886) | 27.3 | iPhone17,2 | Tested | 已反馈白屏、卡顿和去广告通过。已通过双指长按打开插件。设置列表内入口、首页底栏材质和原生点击待真机复验。 |
| 9.6.43 | 26.x | — | Detected | 尚缺完整真机回归 |
| 其他版本 | — | — | Unsupported | 未经验证，不做兼容承诺 |

## 验证原则

1. CI 成功仅标记 Compiled。
2. Runtime 类存在仅标记 Detected。
3. 单次真机成功不自动提升为 Stable。
4. 宿主版本变化后重新进入 Compatibility Cycle。
5. Hook 失配必须安全降级，不允许以崩溃换取功能覆盖。

## 主程序静态基线（2026-12-14）

对用户提供的 `neteasemusic.zip` 中的 `neteasemusic` 文件进行只读格式检查。静态信息与设备运行验证分别记录，不将 SDK 版本误作宿主应用版本。

| 检查项 | 结果 |
| --- | --- |
| 文件格式 | Mach-O 64-bit executable |
| CPU 架构 | ARM64 |
| 构建目标平台 | iOS（platform 2） |
| 最低系统版本 | iOS 15.0 |
| 编译 SDK | iOS 27.2 |
| Mach-O 加载命令 | 145 项，长度校验一致 |
| 宿主 App 版本 | 单凭本次格式检查无法确认 |

原始二进制不纳入公开仓库或构建产物。本次检查不提升当前兼容等级。

### 插件自身回归检查

- 从全部可选项关闭的配置启动，确认插件设置页可正常打开。
- 分别检查配置导入、导出、重置及错误提示；无效输入不得改变已有设置。
- 分别验证搜索、深浅色切换、页面滚动及连续进入退出设置页。
- 单独开启插件界面选项，检查布局、触控、退出后的状态恢复；出现异常立即回退。
- 真机记录设置页首开耗时、卡顿、白屏及崩溃，并将结果与同版本全关闭基线比较。

### Strong compatibility material pipeline

The optional **全量强兼** group uses a separate, reversible renderer. The strategy
switch routes already-enabled tab and mini-player glass and player softening to
this renderer. Navigation, search, player, lyrics controls, comment tools, ordinary
menus, cards, visible list rows and settings have individual opt-ins and detail
pages. No newly registered switch enables itself during an upgrade.

Matching and material selection are separate: tab and mini-player honor their independently saved
renderer preferences, while other candidates use the automatic system material policy.
The compatible option is UIKit thin blur with a subtle rim, not native refraction.
A native effect object does not establish visible refraction on the real host. The selector prioritizes
visible, geometrically valid dock/player instances, including the observed flat
dock host with tab-content evidence. It excludes top headers masquerading as
bottom tabs, offscreen views, explicit component refusals and sensitive surfaces.
Only inert backing fills owned by the renderer may be cleared and restored.
The foreground-only reconciler visits at most 360 views per pass, mounts at most
12 materials (five visible rows) and runs in the default run-loop mode.
Each mounted component retains original controls and touch behavior. The timed
preview keeps its existing isolation and suspends strong compatibility.

Diagnostic output separates current mounts from cumulative applications and
restorations. The last host scan records monotonic uptime and separate matched,
mounted and native-effect counts; entering a plugin sheet does not overwrite it. Actual host visibility and visual quality still require iPhone
validation. A class-name/geometry match alone must not be reported as a verified
screen effect; unrecognized custom controls are left unchanged.


### Pro settings navigation

The root is a text-only seven-category menu, with project status at its bottom.
Existing preference IDs, default values, import/export formats and rollback
semantics are unchanged. Feature categories are presentation projections of the
existing registry, not new feature implementations. Global search excludes the
root-only project status. Component verification remains reachable from the
visual workflow as well as advanced settings.

The RN settings route accepts only the specific settings module, selects its
visible RN scroll container, and preserves the host's initial top and bottom
insets when it inserts its own row. Legacy settings remain class-bound. This
implementation is independent of the third-party reference; actual placement on
the user's host remains a device acceptance requirement.

The Pro root uses stacked navigation search, three text-only flat functional groups
and a final about row, using semantic system background and subtle native separators.
The about page shares the same flat system appearance and
navigates to engineering details rather than replacing its own contents. The
bottom-bar editor offers scoped draft presets for default, compatible clear,
native clear and the tab-only floating layout. Presets update the local sample;
only the existing Save action persists the parameters. Neither a preset nor its
preview changes host appearance until the corresponding feature is enabled.
