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
- `NCMEnhance-UIKit` 产物含 `result.json`、浅色与深色界面页、预览页截图。挂载断言不代替视觉验收。
- 生成安装包后继续运行模拟器测试。模拟器失败或不可用时，不能仅因存在安装包就认定构建通过。
- 正式发布仍须在目标设备和客户端版本上单独验证入口、启动、交互及白屏问题。

## 发布通道

- Development：持续开发，不承诺完整兼容。
- Alpha：核心架构成型，允许明显缺失。
- Beta：主要功能完成，进入广泛回归。
- RC：功能冻结，只接受阻断发布的问题修复。
- Stable：全部关键 Release Gate 通过。

## 版本规则

采用 MAJOR.MINOR.PATCH。预发布使用 alpha.N、beta.N、rc.N。宿主兼容性变化必须同步更新 Compatibility Matrix 与 Release Notes。
