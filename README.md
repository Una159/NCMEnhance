# NCMEnhance

[![Build](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/Una159/NCMEnhance/actions/workflows/build.yml) [![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

**简体中文** · [English](README.en.md)

面向网易云音乐 iOS 客户端的体验增强与界面研究项目，采用 Objective-C、Logos 和 Theos 实现。以保留原有交互、运行稳定性和可逆的外观调整为设计原则。

## 功能

| 模块 | 内容 | 验证状态 |
| --- | --- | --- |
| 体验净化 | 开屏及应用内推广展示管理 | 部分场景已有真机反馈；持续回归 |
| 液态玻璃 | 底栏、迷你播放条及其他局部界面材质 | 实现及模拟器验证；宿主效果待逐项复验 |
| 设置入口 | 设置页内嵌入口及备用入口 | 已有实现；首次显示速度、位置与兼容性待复验 |
| 插件面板 | 分类搜索、深浅色外观、外观参数及布局测量 | 已实现；持续进行界面回归 |
| 配置管理 | 配置导入、导出、预览及恢复 | 已实现；纳入回归测试 |
| 诊断与自检 | 运行状态、兼容性报告及用户主动导出诊断 | 已实现；持续完善诊断准确性 |

新增可选功能默认关闭，避免在尚未确认兼容的环境中主动改变界面。未识别的组件不作为已验证目标。

## 兼容性

| 项目 | 配置 |
| --- | --- |
| 当前软件包版本 | 0.1.2（开发版） |
| 最低部署目标 | iOS 15.0 |
| CPU 架构 | arm64 / arm64e |
| 构建环境 | Theos / Xcode |
| 默认打包方案 | Rootless |

最低部署目标仅代表编译设置，并不表示支持该版本及以上的所有设备或网易云音乐版本。已验证组合和待验证项目见 [兼容性记录](Docs/COMPATIBILITY.md)。

## 工程结构

```text
Sources/
├── Core/       配置、状态、兼容性及诊断
├── Features/   功能模块与界面适配
└── Settings/   插件设置、外观与诊断面板
Tests/          单元测试与独立 UIKit 回归
Docs/           兼容性与发布规范
experimental/  独立实验模块（不并入主插件）
```

## 构建与发布

查看 [GitHub Actions](https://github.com/Una159/NCMEnhance/actions) 获取与提交对应的构建记录和归档产物。主项目产物与实验模块独立归档；测试诊断不视为发布包。

项目区分编译通过、模拟器验证和真机回归。正式稳定版本必须满足 [发布质量门槛](Docs/RELEASE.md)，不会将一次构建成功标记为全面兼容。

## 问题反馈

提交 [Issue](https://github.com/Una159/NCMEnhance/issues) 时，请附上网易云音乐版本、iOS 版本、NCMEnhance 版本或构建编号、复现步骤，以及必要的诊断报告。请先移除账号、令牌和个人信息。

## 许可证

[MIT License](LICENSE) · Maintained by Una159

独立开源项目，与网易云音乐官方无关联。网易云音乐及相关商标归其权利人所有。
