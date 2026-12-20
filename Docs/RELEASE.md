# Release Engineering

## 生命周期

Discovery → Compatibility → Architecture → Implementation → Integration → Hardening → Verification → Beta → RC → Stable → Maintenance → EOL

当前阶段：**Development / Integration / Hardening**。

## Release Gate

正式版本必须依次通过：

1. Build — Theos/CI 完整编译及打包成功。
2. Static Check — 无明显 ABI、头文件、架构或打包配置错误。
3. Runtime Contract — 关键 Hook 的类、Selector、签名与宿主版本一致。
4. Injection — 目标进程可正常加载插件。
5. Launch — 冷启动/热启动无插件引入的崩溃与阻塞。
6. Feature Regression — 核心功能逐项回归。
7. Performance — 启动扫描、Hook 与 UI 处理不存在不可接受的额外延迟。
8. Crash-free — 重复进入页面、前后台切换与常见生命周期稳定。
9. Compatibility — 目标 App/iOS/设备组合完成记录。
10. Release — Tag、产物、校验信息、Release Notes、Known Issues 完整。

任一关键 Gate 未通过，不得标记 Stable。

## UIKit 回归

在装有 Xcode 和 iOS Simulator 运行时的 Mac 上，从仓库根目录运行：

```sh
python3 Tests/Simulator/run_simulator.py --output /tmp/NCMEnhance-UIKit
```

测试在新建的模拟器中运行独立应用，直接编译主目标的 Objective-C 源文件，不加载 `Tweak.xm`、网易云音乐或其他应用数据。脚本只删除自己创建的模拟器。每次执行包含一次真实的 60 秒预览倒计时。后台处理通过发送通知验证，不等于系统挂起或恢复测试。

- 检查默认开关、组件授权、触摸、尺寸变化、样式冲突与还原，以及插件设置页跳转。
- 同一主队列任务内对底栏连续请求 256 次布局，检查至少 255 次复用、至多一次完整策略检查。每次仍核对样式归属；组件撤销、开关编辑、预览切换和下一次主队列校验不能沿用旧结果。此处统计路径次数，不是帧率或耗时承诺。
- 先预热 UIKit 模块缓存，最多三个并行任务分文件编译，链接签名成功后才创建测试设备。构建计时见 `build.json`；出现编译超时可从日志定位具体源文件。失败诊断单独归档，不能视为通过。
- 无需 Xcode 即可运行调度及报告校验：`python3 -B -m unittest discover -s Tests/Simulator -p 'test_runner.py' -v`。这些测试不能代替 UIKit 运行。
- `NCMEnhance-UIKit` 产物含 `result.json`、浅色与深色界面页、预览页和验收记录页截图。挂载断言不代替视觉验收。
- 生成安装包后继续运行模拟器测试。模拟器失败或不可用时，不能仅因存在安装包就认定构建通过。
- 正式发布仍须在目标设备和客户端版本上单独验证入口、启动、交互及白屏问题。

## 真机逐项验收

1. 在「界面功能 → 60 秒视觉预览」中选一个已确认的组件效果。先分开测底栏玻璃、播放条玻璃，不必永久打开功能。没有已确认的组件时先核对「主界面组件验证」，不要用开关代替确认。
2. 返回目标页面，查看是否出现效果，并尝试切换标签、点按播放条等原有操作。到时或手动结束后检查是否恢复到原来的开关状态。返回「视觉预览 → 验收记录」，点对应行记录观察结果。
3. 「曾挂载」只表示插件检测到样式，不代表效果可见。仅当曾挂载、没有检测到样式冲突且手动结束或正常到时，才可人工标记「显示与操作正常」。未挂载或中断也能记录白屏、未见效果、错位或遮挡、点击失效、卡顿或延迟。异常是使用者观察，不是原因判定。
4. 六项分别保留本进程内最近一次结果。重新开始某项会替换该项旧记录；未获准开始不会删除旧记录。可撤销单条标记或清空整组，不影响组件确认、开关和测试备份。
5. 需要反馈时点分享按钮。文本仅包含构建号、短提交号、客户端和系统版本、已预览项的时长、结束原因、挂载证据及手动标记。不自动发送，不附带完整诊断、界面截图、账号或运行时类名。**结束进程后记录消失**；若出现闪退，另记下当时测试的项目和构建号。

模拟器使用合成组件验证记录和界面流程，不能替代上述真机操作，也不能自动通过发布门槛。

## 发布通道

- Development：持续开发，不承诺完整兼容。
- Alpha：核心架构成型，允许明显缺失。
- Beta：主要功能完成，进入广泛回归。
- RC：功能冻结，只接受阻断发布的问题修复。
- Stable：全部关键 Release Gate 通过。

## 版本规则

采用 MAJOR.MINOR.PATCH。预发布使用 alpha.N、beta.N、rc.N。宿主兼容性变化必须同步更新 Compatibility Matrix 与 Release Notes。
