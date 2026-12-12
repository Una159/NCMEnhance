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
| 9.6.43 (7886) | 27.3 | iPhone17,2 | Tested | 真机诊断已确认宿主加载、设置入口、启动广告 Hook 与运行时组件；仍处 Integration / Hardening，尚未宣告 Stable |
| 9.6.43 | 26.x | — | Detected | 尚缺完整真机回归 |
| 其他版本 | — | — | Unsupported | 未经验证，不做兼容承诺 |

## 验证原则

1. CI 成功仅标记 Compiled。
2. Runtime 类存在仅标记 Detected。
3. 单次真机成功不自动提升为 Stable。
4. 宿主版本变化后重新进入 Compatibility Cycle。
5. Hook 失配必须安全降级，不允许以崩溃换取功能覆盖。
