# NeteaseCloudMusic-Tweak

网易云音乐 iOS 插件项目。当前主线是**诊断基础版**，不是功能完整版。

## 现状
- 根目录原先误导入了高德地图源码和包配置，已纠正。原始导入仍可在 Git 历史的 `8c8562b` 查阅。
- 旧 README 声称的广告拦截、界面美化尚未恢复；旧源仓库无法访问。
- 主线只在 `com.netease.cloudmusic` 内报告版本与候选类存在性，不替换宿主方法。
- 0.1.1 合并用户上传的 `NeteaseObserver.m` 思路：启动及延迟 3 秒各扫描一次宿主和内嵌框架中的广告相关类名，每轮最多记录 100 项；仅输出类名，不读取用户数据、不修改宿主状态。
- `experimental/NaiWa/` 保留独立 UI、配置、运行时诊断原型，未经真机验证。
- `examples/PocketGreeting.m` 保存用户提供的 Objective-C 示例，不参与打包。

## 编译
在安装 Xcode 与 Theos 的 Mac 上运行 `make package FINALPACKAGE=1`；默认 rootless、arm64/arm64e、iOS 15+。
实验原型可单独使用 `make -C experimental/NaiWa package FINALPACKAGE=1`。
GitHub Actions 构建两个独立包，构建成功不代表宿主兼容。

## 后续开发
先由真机日志确认宿主类和方法签名，再接入可关闭的功能；不安装未经验证的钩子。

MIT
