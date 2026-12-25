# NCMEnhance

[![Build iOS tweak](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml)
![Version](https://img.shields.io/badge/version-0.1.2-orange)
![Platform](https://img.shields.io/badge/platform-iOS-lightgrey)
![License](https://img.shields.io/badge/license-MIT-blue)
![Stage](https://img.shields.io/badge/stage-Development%20%2F%20Integration-yellow)

**NCMEnhance** 是面向网易云音乐 iOS 客户端的轻量化体验增强项目，基于 Objective-C、Logos 与 Theos 构建。项目以运行稳定性、版本兼容性和可维护性为主要设计目标。

## 功能

| 模块 | 状态 |
| --- | --- |
| 开屏体验优化 | 测试版 |
| 运行时兼容性诊断 | 已实现 |
| 分项广告与推广控制 | 候选组件适配，待真机验证 |
| RN 设置入口 | 识别设置模块后使用独立滚动区域入口，待真机验证 |
| 原生界面增强 | 独立实验原型 |

当前版本为 **0.1.2 Development**，工程阶段为 **Integration / Hardening**。CI 构建成功只代表源码可编译，不等同于宿主兼容或真机功能验证；正式发布必须通过 Docs/RELEASE.md 定义的 Release Gate。

## 运行环境

| 项目 | 配置 |
| --- | --- |
| 目标应用 | 网易云音乐 iOS（`com.netease.cloudmusic`） |
| 最低部署目标 | iOS 15.0 |
| CPU 架构 | arm64 / arm64e |
| 默认打包方式 | Rootless |
| 构建工具 | Theos / Xcode |

最低部署目标仅表示编译配置，具体应用版本及系统兼容性以实际测试结果为准。

## 项目结构

```text
.
├── Tweak.xm                        # 主模块
├── Makefile                        # Theos 构建配置
├── control                         # 软件包元数据
├── NeteaseCloudMusicTweak.plist    # 目标应用过滤配置
├── MobileCompiler.json             # 移动端编译配置
├── experimental/NaiWa/             # 独立界面实验模块
├── examples/                       # 示例代码
└── .github/workflows/build.yml     # CI 构建流程
```

## 构建

在已配置 Xcode、Theos 和相应 iOS SDK 的 macOS 环境中执行：

```sh
make package FINALPACKAGE=1
```

实验模块可独立编译：

```sh
make -C experimental/NaiWa package FINALPACKAGE=1
```

GitHub Actions 提供自动构建及 DEB 产物归档。构建记录与对应产物可在 [Actions](https://github.com/Una159/NCMEnhance/actions) 查看。

## 工程状态

项目采用分层验证状态：Implemented → Compiled → Runtime Detected → Device Verified → Stable。兼容性以 Docs/COMPATIBILITY.md 为准，发布流程与质量门槛见 Docs/RELEASE.md。

## 兼容性与反馈

提交 Issue 时建议附上应用版本、iOS 版本、NCMEnhance 版本、问题复现步骤及相关日志。请勿提交包含账号信息或个人数据的日志。

## License

[MIT License](LICENSE)
