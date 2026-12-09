# NeteaseCloudMusic-Tweak

网易云音乐 iOS 插件项目。当前主线是**0.1.2 开屏自动跳过测试版**，尚未真机验证。

## 现状
- 根目录原先误导入了高德地图源码和包配置，已纠正。原始导入仍可在 Git 历史的 `8c8562b` 查阅。
- 旧 README 声称的广告拦截、界面美化尚未恢复；旧源仓库无法访问。
- 主线仅在 `com.netease.cloudmusic` 内运行；保留诊断，新增可关闭的开屏自动跳过。
- 0.1.1 合并用户上传的 `NeteaseObserver.m` 思路：启动及延迟 3 秒各扫描一次宿主和内嵌框架中的广告相关类名，每轮最多记录 100 项；仅输出类名，不读取用户数据、不修改宿主状态。
- `experimental/NaiWa/` 保留独立 UI、配置、运行时诊断原型，未经真机验证。
- `examples/PocketGreeting.m` 保存用户提供的 Objective-C 示例，不参与打包。

## 编译
在安装 Xcode 与 Theos 的 Mac 上运行 `make package FINALPACKAGE=1`；默认 rootless、arm64/arm64e、iOS 15+。
实验原型可单独使用 `make -C experimental/NaiWa package FINALPACKAGE=1`。
GitHub Actions 构建两个独立包，构建成功不代表宿主兼容。

## 0.1.2 二进制验证
- 用户提供的主程序为 arm64 Mach-O，UUID `FAF2B095-7FB6-3390-88E4-4CBAC3BA2CAE`，cryptid=0，包含 31,361 个可读取的 ObjC 类。
- `NMLaunchAdSubBaseView` 中实际存在 `layoutSubviews`（v16@0:8）、`skipAction`（v16@0:8）、`topRightSkipBtn`（@16@0:8）、`delegate`（@16@0:8），跳过按钮 ivar 类型为 NETintButton。
- 仅在运行时再次验证类、继承关系、方法签名后开启钩子；等待原生跳过按钮可见且可用，再调用宿主原生跳过操作。每个视图最多调用一次；不修改广告请求、会员权限、奖励逻辑或其他页面。
- 默认开启；宿主 NSUserDefaults 键 `UNA.AutoSkipLaunchAd` 可设为 false（当前无图形化开关）。卸载插件即可恢复原行为。
- 真机需验证冷启动、未出现广告时启动、广告可跳过时自动跳过、进入首页及反复启动无闪退。未实现其他广告位置的过滤。

MIT
