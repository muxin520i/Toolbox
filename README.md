# 工具箱

一个 iOS 原生浏览器，基于开源项目 **[crabrowser/cra](https://github.com/crabrowser/cra)**（MIT，1.8k+ stars）的 iPhone 版移植：Arc Search 风格，空格（Spaces）、固定标签页、搜索即浏览、页面摘要和内容拦截。

- 原生 SwiftUI + WKWebView，iOS 17 起
- 源码来自 crabrowser/cra，许可证见 [LICENSE](LICENSE)
- 未上架 App Store，需要自己签名安装

## 安装

**下载页**：<https://muxin520i.github.io/Toolbox/> —— 最新版本号、更新内容、下载按钮和安装步骤都在这一页，手机也能直接打开。

也可以去 [Releases](https://github.com/muxin520i/Toolbox/releases/latest) 直接取 `VideoLinker-unsigned.ipa`（装好后桌面显示「工具箱」）。

准备一台 Windows 或 Mac、一根数据线、一个 Apple ID，用 Sideloadly 签名装进手机，全程免费。免费账号签的包 **7 天有效**，到期重签一次即可，数据不会丢。

完整步骤（含信任证书、开发者模式、常见报错）见 **[安装教程.md](安装教程.md)**。

想自己出包：

| 方式 | 需要 | 说明 |
| --- | --- | --- |
| Xcode | 一台 Mac | 打开 `iOS/Cra.xcodeproj`，选自己的手机按 ⌘R |
| GitHub Actions | 一个 GitHub 仓库 | 推代码自动编译，在 Artifacts 里取 ipa |

## 功能

- **空格（Spaces）**：把标签页按主题分组，侧栏切换；侧栏可通过 iCloud 与 Mac 版同步（需 iCloud 权限）
- **固定标签页**：钉在侧栏顶部，记住是从哪个页面打开的，可以随时跳回
- **搜索即浏览**：地址栏输入即搜，顶部搜索面板出建议和整页结果
- **Browse for Me / 页面摘要**：本机 Apple Intelligence 模型生成页面概览（需要 iOS 26+，不支持时自动隐藏）
- **语音搜索**：按住说话转文字搜索（系统语音识别，本机处理）
- **内容拦截**：内置广告 / 追踪器过滤规则
- **阅读模式、页面翻译**：正文提取、翻译整页
- **无痕浏览**：隐私标签、切后台自动遮盖
- **下载管理器**：查看和打开下载的文件
- **手势与快捷键**：左右滑切换标签、长按菜单、外接键盘快捷键
- **主屏小组件**（搜索 Widget）、**分享扩展**（在其他 App 里把链接存进标签 / 收藏）
- **多套 App 图标**、浅色 / 深色主题跟随系统

## 代码结构

```
iOS/                 iPhone App（Cra.xcodeproj、Cra、CraShare、CraWidgets）
Packages/CraCore/    无 UI 的共享逻辑包（模型、导入、布局等）
resources/           本地化文案、过滤规则、字体、图标
scripts/             本地化生成脚本（构建时用）
```

## 版本记录

> 只保留最近 5 条。发新版时把第 6 条起删掉，更早的记录看 git 历史。

**版本号规则（2026-11-09 起生效）**：版本号写成 `x.y.z`，每次发版在最后一段加 `0.0.1`–`0.0.7`，改动多就多加、改动少就少加。`x` 最多到 9、`y` 最多到 99；`1.9.99` 的下一版直接是 `2.0.1`，`2.9.99` 的下一版直接是 `3.0.1`，不再出现 `1.10.0` 这种第二段进位的写法。括号里的 build 号每版 +1。

**发版流程**：构建通过后给这一版打一个 `v<版本号>` 的 Release，把 `VideoLinker-unsigned.ipa` 和 `VideoLinker-source.zip` 一起挂上去，再把 `README.md` 与 `/workspace` 下的两个产物同步更新。下载页 <https://muxin520i.github.io/Toolbox/> 会自动读取最新 Release，不需要改 `docs/index.html`。

### v2.0.28 移植开源浏览器 crabrowser/cra

- 用 GitHub 上 1.8k+ stars 的 MIT 开源 iOS 浏览器 **crabrowser/cra** 的 iPhone 源码整体替换原来的自带浏览器
- 包名 `com.example.VideoLinker`（分享扩展 / 小组件为 `.share` / `.widgets`），桌面显示名「工具箱」，版本 2.0.28（build 31）
- 移除 iCloud、App 组、默认浏览器等需要开发者证书能力的 entitlements，去掉 DEVELOPMENT_TEAM，自签安装不受限制（iCloud 同步 / 分享扩展的 App Group 收件箱会不可用，其余功能正常）
- 构建改为 `macos-26` runner、`iOS/Cra.xcodeproj` 的 `Cra` scheme，仅依赖本地 `Packages/CraCore`
- 修正两处新版编译器报错（`Boost.compose` 类型检查超时、`FolderShareLink.picked` 局部变量遮蔽）

### v2.0.27 只保留浏览器

- 删掉播放、列表、签到、设置四个标签以及 WebDAV、SMB、DLNA、局域网互传、备忘录、本地视频、图片工具、归档、同步、换机备份、站点数据等全部非浏览器功能
- 播放器、下载管理、分享扩展一并移除；嗅探结果面板只保留查看地址和复制链接（图片仍可预览与存相册）
- 首页直接进入浏览器，不再有底部标签栏

### v2.0.26 修「勾选网站数据后生成备份包闪退」

- 网站数据改为逐文件读取、压缩、写临时归档文件，总量 64MB、单文件 12MB 封顶，Cookie 读回主线程加超时兜底

### v2.0.25 备份包在「文件」App 里能直接看到

- 备份包改写到 `Documents/工具箱备份/`，文件名带日期时分，自动保留最近 5 份

### v2.0.24 修「点换机备份就闪退」

- 去掉系统 Toggle 与 WebKit 站点查询，改用磁盘统计；新增崩溃记录
