<p align="center">
  <img src="marketing/logo/singularity-icon-1024.png" width="128" alt="Singularity 图标：一个黑洞，刘海的像素吉祥物在其轨道上运行">
</p>

<h1 align="center">Singularity&nbsp;<img src="docs/images/mascot.gif" height="34" alt=""></h1>

<p align="center"><b>终端和浏览器，都在同一个刘海里。</b></p>

<p align="center">
  <a href="README.md">English</a> | 简体中文
</p>

<p align="center">
  <a href="https://github.com/koc-Z3/Singularity/releases/latest"><img src="https://img.shields.io/github/v/release/koc-Z3/Singularity?style=flat-square&color=E8865A" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 或更高版本">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-111827?style=flat-square" alt="Apple 芯片和 Intel">
  <img src="https://img.shields.io/badge/License-GPL--3.0-111827?style=flat-square" alt="GPL-3.0 许可证">
</p>

Singularity 把终端、网页浏览器和你的编程智能体放进 Mac 的刘海里。
当智能体请求权限或提出问题时，刘海会显示该请求。
你在那里作答，然后继续工作。

https://github.com/user-attachments/assets/87cf8746-dcde-4207-9f9d-1f0abf2968bb

```bash
curl -fsSL https://raw.githubusercontent.com/koc-Z3/Singularity/main/scripts/install.sh | bash
```

- [Singularity 的功能](#singularity-的功能)
- [系统要求](#系统要求)
- [快速开始：安装 Singularity](#快速开始安装-singularity)
- [授予权限](#授予权限)
- [连接你的编程智能体](#连接你的编程智能体)
- [使用 Singularity](#使用-singularity)
- [键盘快捷键](#键盘快捷键)
- [自定义 Singularity](#自定义-singularity)
- [隐私与网络使用](#隐私与网络使用)
- [从源代码构建 Singularity](#从源代码构建-singularity)
- [项目结构](#项目结构)
- [卸载 Singularity](#卸载-singularity)
- [故障排除](#故障排除)
- [已知限制](#已知限制)
- [致谢](#致谢)
- [许可证](#许可证)

## Singularity 的功能

| 功能 | 你可以做什么 |
|---|---|
| 终端标签页 | 在刘海中打开 shell。刘海收起后，历史记录仍会保留。 |
| 浏览器标签页 | 在刘海中打开网页（WebKit）。可以使用书签、按站点缩放、深色模式以及 Chrome 扩展（macOS 15.4 或更高版本）。 |
| 智能体请求 | 允许或拒绝 Claude Code、Codex、OpenCode、OpenClaw 或 Hermes 的权限请求。回答它们的问题。 |
| 完成提醒 | 智能体完成时，收起的刘海会显示提示，例如“Claude done · 4m 12s”。 |
| 顶栏 | 查看正在播放的歌曲（在刘海的浏览器标签页中也能显示）、电池、下一个日程、天气，以及你各项 AI 套餐的用量。 |
| AI 用量 | 查看 17 家 AI 服务商的配额和重置时间。Singularity 使用 OpenUsage 0.6.28 的服务商插件。 |
| 文件架 | 把文件拖到刘海上保存。再把它们拖出到 Finder、某个应用或终端标签页。 |
| 收起刘海中的音乐 | 播放音乐时，收起的刘海会显示专辑封面和一个小型可视化效果。 |
| 显示器 | 在内建屏幕、主屏幕、你选定的屏幕，或指针所在的屏幕上显示刘海。 |
| 键盘 | 指针位于展开的刘海内时，无需点击即可直接输入。指针移出后，键盘回到你的应用。 |

<p align="center">
  <img src="docs/images/browser.png" width="640" alt="展开的刘海中的一个浏览器标签页，顶栏显示正在播放的歌曲">
</p>

<table>
  <tr>
    <td align="center"><img src="docs/images/permission.png" alt="刘海中的三个智能体：Claude Code 需要批准，按钮为 Deny、Allow Once、Bypass 和 Ignore"><br><sub>回复你的智能体</sub></td>
    <td align="center"><img src="docs/images/calendar.png" alt="顶栏中的日历：12 月 25 日显示圣诞节和圣诞晚餐"><br><sub>你的日历，一键即达</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/finish-alert.png" alt="收起的刘海显示 OpenCode done · 45s"><br><sub>收起刘海中的完成提醒</sub></td>
    <td align="center"><img src="docs/images/closed-notch-music.png" alt="播放音乐时，收起的刘海显示专辑封面和跳动的条形"><br><sub>收起刘海中的音乐</sub></td>
  </tr>
</table>

## 系统要求

- macOS 14 Sonoma 或更高版本。浏览器扩展需要 macOS 15.4 或更高版本。
- 配备 Apple 芯片或 Intel 处理器的 Mac。
- 带摄像头刘海的屏幕，或不带刘海的屏幕。在不带刘海的屏幕上，Singularity 会显示一条刘海形状的黑色长条。
- 可选：一个或多个编程智能体（Claude Code、Codex、OpenCode、OpenClaw、Hermes）。
- 可选：Node.js 或 Bun，用于 AI 用量的费用明细（见[隐私与网络使用](#隐私与网络使用)）。

## 快速开始：安装 Singularity

> **你必须允许的事项。** Singularity 是免费的，没有付费的 Apple 开发者许可，因此 Apple 不会为它做公证。
>
> - **一条命令安装：** 无需额外步骤。用 `curl` 下载的文件不会被隔离，因此 macOS 会直接打开应用。
> - **DMG 安装：** 需要一次性在 **System Settings**（系统设置）> **Privacy & Security**（隐私与安全性）中点击 **Open Anyway**（仍要打开）（步骤如下）。
> - **两者都需要：** 为 Singularity 打开 **Accessibility**（辅助功能），否则 ⌘O 快捷键不起作用。只有当你使用日历、定位服务和自动化时，macOS 才会请求相应权限。见[授予权限](#授予权限)。
> - **每次更新后：** macOS 会把新版本视为一个新应用。请再次打开这些权限。

Singularity 是免费的。该应用使用 ad-hoc 签名。由于项目没有付费的 Apple 开发者会员资格，Apple 不会为它做公证。
### 用一条命令安装

打开终端并输入：

```bash
curl -fsSL https://raw.githubusercontent.com/koc-Z3/Singularity/main/scripts/install.sh | bash
```

该命令会下载最新版本，校验其 SHA-256，把 `Singularity` 复制到 `Applications` 文件夹并打开它。用 `curl` 下载的文件不会被隔离，因此 macOS 不会阻止首次启动。脚本位于 [scripts/install.sh](scripts/install.sh)。

### 从 DMG 安装

从下载的 DMG 安装应用后，macOS 会阻止它首次启动，因为 Apple 不为它做公证。请一次性完成以下步骤。

1. 从[发布页面](https://github.com/koc-Z3/Singularity/releases)下载 `Singularity-<version>.dmg`。
2. 打开该 DMG 文件。
3. 将 `Singularity` 拖到 `Applications` 文件夹。
4. 从 `Applications` 文件夹打开 `Singularity`。
5. macOS 会显示“Apple 无法验证 Singularity 是否包含恶意软件”的提示。点击 **Done**（完成）。
6. 打开 **System Settings** > **Privacy & Security**。
7. 向下滚动到 **Security**（安全性）。找到关于 Singularity 的提示。
8. 点击 **Open Anyway**。
9. 输入你的密码或使用 Touch ID。
10. 再次点击 **Open Anyway**。

Singularity 会在菜单栏中显示一个图标。Singularity 不会在 Dock 中显示图标。

> **注意：** DMG 中还有一个 `Licenses` 文件夹。它包含 Singularity 的许可证，以及 Singularity 所用项目的许可证。

## 授予权限

macOS 对每项权限只请求一次。之后你可以在 **System Settings** > **Privacy & Security** 中更改每项权限。

| 权限 | Singularity 为什么需要它 | macOS 何时请求 |
|---|---|---|
| Accessibility（辅助功能） | 键盘快捷键（默认为 ⌘O） | 首次启动时。**Settings**（设置）> **Shortcut Keys**（快捷键）中会显示它是否已开启。 |
| Calendars（日历） | 顶栏中的下一个日程 | 当你开启日历项时 |
| Location Services（定位服务） | 你所在位置的天气 | 当你通过 **Use my location**（使用我的位置）开启天气项时 |
| Automation（自动化） | **Jump to** 智能体的终端标签页（Terminal、iTerm2） | 第一次点击 **Jump to** 时 |

要开启 Accessibility：

1. 展开刘海并点击齿轮图标。
2. 点击 **Shortcut Keys** > **Open System Settings**（打开系统设置）。
3. 开启 **Singularity**。如果列表中没有 Singularity，点击 **+** 并选择 `/Applications/Singularity.app`。

开启权限后，快捷键会在几秒后生效。你无需再次打开 Singularity。

> **注意：** 每个发行版都使用 ad-hoc 签名。因此，macOS 会把每个新版本视为一个新应用。更新后，请再次开启这些权限。对于 Accessibility，请用 **−** 将 Singularity 从列表中移除，再用 **+** 重新添加。

## 连接你的编程智能体

首次启动时，Singularity 会询问：“要在刘海中显示你的编程智能体吗？”

- 点击 **Add Hooks**（添加钩子），连接已安装在你 Mac 上的智能体。
- 点击 **Not Now**（暂不），保持智能体原样。你之后可以在 **Settings** > **Agents**（智能体）中添加钩子。

钩子是智能体设置中的一个小条目。智能体在向你提问之前会运行该钩子。Singularity 只修改下表中的文件：

| 智能体 | Singularity 修改的文件 |
|---|---|
| Claude Code | `~/.claude/settings.json`（`hooks` 中的条目）。仅在 `~/.claude` 文件夹存在时。 |
| Codex | `~/.codex/hooks.json`。仅在 `~/.codex` 文件夹存在时。 |
| OpenCode | `~/.config/opencode/plugins/singularity.js` 和 `~/.config/opencode/opencode.json` |
| OpenClaw | `~/.openclaw/hooks/singularity-openclaw` 和 `~/.openclaw/openclaw.json` |
| Hermes | `~/.hermes/plugins/singularity` 以及 Hermes 设置中的插件列表。仅在 `~/.hermes` 文件夹存在时。 |

Singularity 还会把它的桥接程序复制到 `~/.singularity-app/bin/singularity-bridge`。Singularity 会保留所有并非由它写入的钩子。

请求到达刘海的流程：

1. 智能体运行钩子。
2. 钩子启动 `singularity-bridge`。
3. 桥接程序把请求发送给 Singularity。
4. 你在刘海中点击一个按钮。
5. 桥接程序把你的回答交给智能体。

如果 Singularity 没有打开，桥接程序会立即停止。此时智能体会像往常一样在它自己的窗口中向你提问。

## 使用 Singularity

### 打开和关闭刘海

- 将指针移到刘海上。刘海会展开。
- 将指针从刘海移开。刘海会收起。
- 按 **⌘O** 可在任何应用中打开或关闭刘海。
- 点击菜单栏图标并选择 **Open Notch**（打开刘海）。
- 点击标签栏右端的锁，或在刘海展开时按 **⌘L**，可让刘海保持展开。此时会显示橙色的“Locked”（已锁定）标志。再次点击锁或按 **⌘L**，刘海即可重新收起。**⌘O** 会关闭刘海并解除锁定。

### 终端标签页和浏览器标签页

<p align="center"><img src="docs/images/demo-browser.gif" width="720" alt="刘海展开，点击地球图标打开一个浏览器标签页，然后输入网址"></p>

- 点击标签栏中的终端图标，打开新的终端。
- 点击地球图标，打开新的浏览器标签页。首先要在 **Settings** > **Browser**（浏览器）中开启 **Browser tabs**（浏览器标签页）。
- 点击标签页上的 **×** 将其关闭。
- 把文件架中的文件拖到终端标签页上。终端会输入该文件的路径。

### 回复智能体

<p align="center"><img src="docs/images/demo-permission.gif" width="720" alt="一个权限请求从收起的刘海下方弹出；点击一次 Allow Once"></p>

当智能体需要你时，刘海下方会展开一个小面板。整个刘海不会展开，因此该面板不会遮挡你的工作。

| 按钮 | 作用 |
|---|---|
| **Allow Once**（仅允许一次） | 允许这一次请求。 |
| **Deny**（拒绝） | 拒绝这次请求。 |
| **Bypass**（跳过） | 允许这次请求，以及该智能体会话之后的所有权限请求。 |
| **Ignore**（忽略） | 不作回答。刘海收起。智能体会在它自己的应用或终端中向你提问。 |
| **Jump to** _应用_ | 打开该智能体所在的应用或终端标签页。 |

对于提问，点击一个选项即可。要自己写回答，点击 **Other… type your own answer**（其他……输入你自己的答案），输入回答并点击 **Send**（发送）。

> **注意：** 请求位于刘海中时，智能体会一直等待。钩子允许它最多等待 24 小时。如果你想在智能体自己的窗口中回答，请点击 **Ignore**。

### 顶栏

<p align="center"><img src="docs/images/top-bar.png" width="600" alt="按住 ⌘：顶栏各项周围会显示虚线轮廓"></p>

<p align="center"><img src="docs/images/demo-top-bar.gif" width="720" alt="按住 ⌘ 并把电池拖到顶栏中的新位置"></p>

- 按住 **⌘** 并拖动某一项，可将其移到其他位置。
- 点击媒体项、日历项或 AI 用量项可查看更多内容。
- 如果空间不足，设置不允许你添加更多项。

## 键盘快捷键

| 快捷键 | 作用 | 位置 |
|---|---|---|
| **⌘O** | 打开或关闭刘海。它也会解除已锁定刘海的锁定。 | 在所有应用中 |
| **⌘L** | 锁定展开的刘海，使其保持展开。再次按下可解锁。 | 刘海展开时 |
| 按住 **⌘** 并拖动 | 移动顶栏中的某一项 | 在顶栏中 |
| **⌘** 点击书签 | 在新的浏览器标签页中打开该书签 | 在浏览器标签页中 |

要更改 **⌘O** 或 **⌘L**，展开刘海，点击齿轮图标，然后点击 **Shortcut Keys**。点击一个快捷键并按下新的按键。按 Esc 取消。快捷键必须包含 ⌘、⌃ 或 ⌥。这些快捷键需要辅助功能权限。

## 自定义 Singularity

要打开设置，展开刘海并点击齿轮图标。

| 设置页面 | 你可以更改的内容 |
|---|---|
| Notch Size（刘海尺寸） | 收起和展开刘海的宽度与高度、阴影和圆角半径。如果展开的刘海大于屏幕，Singularity 会将其缩小。 |
| Notch Speed（刘海速度） | 悬停展开、展开和收起的延迟、悬停保护区域，以及动画速度。 |
| Font Size（字体大小） | 终端字体大小、刘海亮度和文字亮度。 |
| Shortcut Keys（快捷键） | 打开和关闭刘海的快捷键（默认为 ⌘O），以及锁定展开刘海的快捷键（默认为 ⌘L）。 |
| Display（显示器） | 显示刘海的屏幕，以及在全屏应用下刘海的显现高度。 |
| Browser（浏览器） | 浏览器标签页的开关、外观（System、Light、Dark）、书签栏，以及从 Chrome 或 Brave 导入书签。 |
| Top Bar（顶栏） | 两侧的项目及其顺序。收起刘海中的音乐和文件架。天气（位置、城市、单位）。AI 用量（服务商、顺序、费用明细）。 |
| Agents（智能体） | 智能体钩子（添加或移除）、完成提醒、完成提示音和 Hermes 审批。决策弹窗的停留时间：默认为 4 秒，指针离开后为 2 秒。 |
| API Keys（API 密钥） | 用于后续功能的密钥。Singularity 只将它们保存在你的 macOS 钥匙串中。 |

## 隐私与网络使用

Singularity 没有分析统计，也不做跟踪。Singularity 只会为下列项目连接互联网：

- **天气**（默认关闭）：Singularity 会把你的位置（纬度和经度）或城市名称发送到 [Open-Meteo](https://open-meteo.com/)。
- **AI 用量**（默认关闭）：每个服务商插件都会读取服务商自己的应用或 CLI 保存在你 Mac 上的登录信息，然后向该服务商查询你的用量。
- **费用明细**（AI 用量的一部分）：Singularity 通过 `bunx`、`pnpm dlx`、`yarn dlx`、`npm exec` 或 `npx` 运行 [ccusage](https://github.com/ryoppippi/ccusage) 20.0.2。这会从 npm 源下载 ccusage 包。ccusage 会读取 Claude Code 和 Codex 的本地日志。要停止此行为，请在 **Settings** > **Top Bar** 中关闭 **Cost lines**（费用明细）。
- **浏览器标签页**（默认关闭）：你打开的那些页面。

Singularity 将数据保存在以下位置：

- 设置：`io.github.koc-z3.singularity` 偏好设置。
- 日志和桥接程序：`~/.singularity-app/`
- AI 用量数据：`~/Library/Application Support/Singularity/usage`
- API 密钥：macOS 钥匙串。

## 从源代码构建 Singularity

你需要 Xcode（已用 Xcode 27.2 测试）和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

1. 安装 XcodeGen：

   ```bash
   brew install xcodegen
   ```

2. 获取源代码：

   ```bash
   git clone https://github.com/koc-Z3/Singularity.git
   ```

3. 进入该文件夹：

   ```bash
   cd Singularity
   ```

4. 生成 Xcode 项目：

   ```bash
   xcodegen generate
   ```

5. 构建 DMG：

   ```bash
   scripts/build-dmg.sh
   ```

该脚本会构建一个同时支持 Apple 芯片和 Intel 的应用。它从 `/tmp` 中的源代码副本构建，因此你的个人文件夹路径不会进入应用。它为应用加上 ad-hoc 签名。在生成 DMG 之前，如果应用中含有你的个人文件夹路径、你的姓名或你的 git 邮箱地址，脚本会停止。DMG 会放到 `build` 文件夹中。

要使用证书签名，请提供证书名称或其 SHA-1 值。免费的 Apple 账户可以在 Xcode 中创建“Apple Development”证书（**Settings** > **Accounts** > **Manage Certificates**）。

```bash
SINGULARITY_SIGN_IDENTITY="Apple Development: <name>" scripts/build-dmg.sh
```

> **注意：** 证书包含其 Apple 账户的姓名和邮箱地址。任何拿到该应用的人都能读取这些信息。如果你选择的证书已被吊销或已过期，脚本会停止，因为 Gatekeeper 会拒绝该应用。

如果构建因出现“Metal Toolchain is missing”（缺少 Metal 工具链）而停止，请安装它：

```bash
xcodebuild -downloadComponent MetalToolchain
```

要构建并运行单元测试：

```bash
xcodebuild -project Singularity.xcodeproj -scheme SingularityHooksTest -configuration Debug -derivedDataPath build/dd build CODE_SIGNING_ALLOWED=NO
```

```bash
build/dd/Build/Products/Debug/SingularityHooksTest
```

## 项目结构

```text
Singularity/
├── AA/                        应用的源代码（Swift、SwiftUI）
│   ├── UsagePlugins/          为 AI 用量项运行 OpenUsage 的服务商插件
│   └── Assets.xcassets/       应用图标和图片
├── AA-Bridge/                 singularity-bridge：把智能体的请求从钩子传给应用
├── AA-HooksTest/              测试套件（命令行工具，每项检查输出 PASS 或 FAIL）
├── AA-PTYTest/                终端（SwiftTerm）层的冒烟测试
├── Singularity.xcodeproj/     Xcode 项目，由 XcodeGen 根据 project.yml 生成
├── project.yml                XcodeGen 设置：目标、构建设置、Info.plist 和权限
├── scripts/
│   ├── build-dmg.sh           构建通用版应用和 DMG，并做隐私检查
│   └── install.sh             一条命令安装脚本
├── vendor/
│   ├── mediaremote-adapter/   读取正在播放的歌曲（BSD-3-Clause）
│   └── openusage-0.6.28/      OpenUsage 的服务商插件（MIT）
├── docs/images/               本 README 的截图、演示动图和吉祥物
├── marketing/
│   ├── logo/                  图标及其生成方式（make_icon.py）
│   └── launch-video/          宣传片：剪辑脚本、配乐、创意说明、录制日志
├── LICENSE                    GPL-3.0
├── LICENSES/                  Singularity 所用项目的许可证全文
├── THIRD_PARTY_LICENSES.md    Singularity 使用了什么，以及各自的许可证
├── PLAN.md                    开发计划和状态日志
├── RELEASE_CHECK.md           发布检查及其结果
└── *_PLAN.md, agent.md        较早的计划和给 AI 编程智能体的说明
```

## 卸载 Singularity

1. 展开刘海并点击齿轮图标。
2. 点击 **Agents** > **Remove Hooks**（移除钩子）。Singularity 会从每个智能体中移除它的钩子和插件。`singularity` 这个名字会保留在 Hermes 插件列表中。如有必要，请在 Hermes 设置中移除它。
3. 点击菜单栏图标并选择 **Quit Singularity**（退出 Singularity）。
4. 将 `Singularity.app` 从 `Applications` 文件夹移到废纸篓。
5. 可选：删除 Singularity 的数据：

   ```bash
   rm -rf ~/.singularity-app ~/Library/Application\ Support/Singularity
   ```

   ```bash
   defaults delete io.github.koc-z3.singularity
   ```

   ```bash
   rm -f ~/Library/Preferences/io.github.koc-z3.singularity.plist
   ```

6. 可选：从 **System Settings** > **Privacy & Security** 的列表中移除 Singularity。

## 故障排除

| 问题 | 处理方法 |
|---|---|
| ⌘O 不起作用。 | 查看 **Settings** > **Shortcut Keys** > **Accessibility**。如果它是关闭的，点击 **Open System Settings** 并开启 Singularity。 |
| macOS 提示 Singularity“已损坏”。 | 下载不完整，或者隔离标记有误。请重新下载 DMG。如果问题仍然存在，请运行 `xattr -dr com.apple.quarantine /Applications/Singularity.app`。 |
| 智能体没有显示在刘海中。 | 确认钩子已开启（**Settings** > **Agents**）。然后启动一个新的智能体会话。 |
| 智能体在等待，而刘海没有任何显示。 | 展开刘海。如果请求不在那里，请退出 Singularity。之后智能体会在它自己的窗口中提问。 |
| 刘海没有显示在你的外接屏幕上。 | 在 **Settings** > **Display** > **Show notch on**（在哪个屏幕上显示刘海）中选择屏幕。 |
| 天气项没有数据。 | 为 Singularity 允许定位服务，或在 **Settings** > **Top Bar** 中输入城市。 |

## 已知限制

- Apple 不为 Singularity 做公证。首次启动需要 **Open Anyway**。
- 媒体项通过 mediaremote-adapter 使用 MediaRemote，这是一个 macOS 私有框架。未来的 macOS 版本可能使其失效。届时音乐和 Spotify 会改用 AppleScript。
- 开发者只在 macOS 26 上测试过 Singularity。构建版本支持 macOS 14 及更高版本，但还没有人在 macOS 14 或 15 上测试过它。
- 开发者通过 Rosetta 测试了 Intel 构建版本的逻辑。还没有人在真正的 Intel Mac 上测试过该应用。

## 致谢

Singularity 使用了以下项目的代码和想法。感谢这些项目的作者。

| 项目 | 许可证 | Singularity 使用的部分 |
|---|---|---|
| [boring.notch](https://github.com/TheBoredTeam/boring.notch) | GPL-3.0 | 刘海窗口、其形状、尺寸以及悬停展开行为 |
| [ping-island](https://github.com/erha19/ping-island) | Apache-2.0 | 桥接程序、钩子协议和钩子套接字服务器 |
| [OpenUsage](https://github.com/robinebers/openusage) 0.6.28 | MIT | 17 个服务商插件和宿主 JavaScript（未修改）。用 Swift 重写的插件引擎。 |
| [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) | BSD-3-Clause | 当前正在播放的歌曲 |
| [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) | MIT | 终端 |
| [speaktype](https://github.com/karansinghgit/speaktype) | MIT | 键盘快捷键的事件监听（event tap） |
| [ccusage](https://github.com/ryoppippi/ccusage) | MIT | 费用明细（Singularity 运行它，但不包含它） |
| [Open-Meteo](https://open-meteo.com/) | CC BY 4.0（数据） | 天气数据 |

“OpenUsage”及其标志是 Robin Ebers 的商标。Singularity 不使用它们。Singularity 与 OpenUsage 无关，OpenUsage 也不为 Singularity 背书。
Claude、Codex、OpenCode、OpenClaw、Hermes 以及各服务商标识归其所有者所有。Singularity 与这些公司无关。

## 许可证

Singularity 是自由软件，遵循 [GNU General Public License v3.0](LICENSE)。Singularity 使用此许可证，因为它包含来自 boring.notch（GPL-3.0）的代码。

其他项目的许可证和声明位于 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) 和 [LICENSES](LICENSES) 文件夹中。
