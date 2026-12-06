<p align="center">
  <img src="marketing/logo/singularity-icon-1024.png" width="128" alt="Singularity icon: a black hole with the notch's pixel mascot in orbit">
</p>

<h1 align="center">Singularity&nbsp;<img src="docs/images/mascot.gif" height="34" alt=""></h1>

<p align="center"><b>Terminal and browser, all in one notch.</b></p>

<p align="center">
  English | <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <a href="https://github.com/koc-Z3/Singularity/releases/latest"><img src="https://img.shields.io/github/v/release/koc-Z3/Singularity?style=flat-square&color=E8865A" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-111827?style=flat-square" alt="Apple silicon and Intel">
  <img src="https://img.shields.io/badge/License-GPL--3.0-111827?style=flat-square" alt="GPL-3.0 license">
</p>

Singularity puts a terminal, a web browser and your coding agents into the notch of your Mac.
When an agent asks for permission or asks a question, the notch shows the request.
You answer it there and continue your work.

https://github.com/user-attachments/assets/87cf8746-dcde-4207-9f9d-1f0abf2968bb

```bash
curl -fsSL https://raw.githubusercontent.com/koc-Z3/Singularity/main/scripts/install.sh | bash
```

- [What Singularity does](#what-singularity-does)
- [Requirements](#requirements)
- [Quick start: Install Singularity](#quick-start-install-singularity)
- [Give the permissions](#give-the-permissions)
- [Connect your coding agents](#connect-your-coding-agents)
- [Use Singularity](#use-singularity)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Customise Singularity](#customise-singularity)
- [Privacy and network use](#privacy-and-network-use)
- [Build Singularity from the source code](#build-singularity-from-the-source-code)
- [Project layout](#project-layout)
- [Uninstall Singularity](#uninstall-singularity)
- [Troubleshooting](#troubleshooting)
- [Known limits](#known-limits)
- [Credits](#credits)
- [License](#license)

## What Singularity does

| Feature | What you can do |
|---|---|
| Terminal tabs | Open shells in the notch. The history stays when the notch closes. |
| Browser tabs | Open web pages in the notch (WebKit). Use bookmarks, zoom per site, dark mode and Chrome extensions (macOS 15.4 or later). |
| Agent requests | Allow or deny a permission request of Claude Code, Codex, OpenCode, OpenClaw or Hermes. Answer their questions. |
| Finish alerts | The closed notch shows when an agent finishes, for example "Claude done · 4m 12s". |
| Top bar | See the song that plays (also in a browser tab of the notch), the battery, your next event, the weather and the usage of your AI plans. |
| AI usage | See the quota and the reset time of 17 AI providers. Singularity uses the provider plugins of OpenUsage 0.6.28. |
| File shelf | Drag files onto the notch to keep them. Drag them out to Finder, to an app or to a terminal tab. |
| Music in the closed notch | The closed notch shows the album art and a small visualiser while music plays. |
| Displays | Show the notch on the built-in screen, on the main screen, on a screen that you select, or on the screen that has the pointer. |
| Keyboard | When the pointer is in the open notch, you can type into it without a click. When the pointer goes out, the keyboard goes back to your app. |

<p align="center">
  <img src="docs/images/browser.png" width="640" alt="A browser tab in the open notch, with the song in the top bar">
</p>

<table>
  <tr>
    <td align="center"><img src="docs/images/permission.png" alt="Three agents in the notch: Claude Code needs approval, with Deny, Allow Once, Bypass and Ignore"><br><sub>Answer your agents</sub></td>
    <td align="center"><img src="docs/images/calendar.png" alt="The calendar in the top bar: 25 December shows Christmas Day and Christmas dinner"><br><sub>Your calendar, one click away</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/finish-alert.png" alt="The closed notch says OpenCode done · 45s"><br><sub>Finish alerts in the closed notch</sub></td>
    <td align="center"><img src="docs/images/closed-notch-music.png" alt="The closed notch shows the album art and moving bars while music plays"><br><sub>Music in the closed notch</sub></td>
  </tr>
</table>

## Requirements

- macOS 14 Sonoma or later. Browser extensions need macOS 15.4 or later.
- A Mac with Apple silicon or an Intel processor.
- A screen with a camera notch, or a screen without one. On a screen without a notch, Singularity shows a black bar with the shape of a notch.
- Optional: one or more coding agents (Claude Code, Codex, OpenCode, OpenClaw, Hermes).
- Optional: Node.js or Bun, for the cost lines of AI usage (see [Privacy and network use](#privacy-and-network-use)).

## Quick start: Install Singularity

> **What you have to allow.** Singularity is free and has no paid Apple Developer licence, so Apple does not notarise it.
>
> - **One-command install:** no extra step. A download with `curl` is not quarantined, so macOS opens the app.
> - **DMG install:** one time, click **Open Anyway** in **System Settings** > **Privacy & Security** (steps below).
> - **Both:** turn on **Accessibility** for Singularity, or the ⌘O shortcut does nothing. macOS asks for Calendars, Location Services and Automation only when you use those items. See [Give the permissions](#give-the-permissions).
> - **After each update:** macOS sees the new version as a new app. Turn on the permissions again.

Singularity is free. The app has an ad-hoc signature. Apple does not notarise it, because the project does not have a paid Apple Developer membership.
### Install with one command

Open Terminal and enter:

```bash
curl -fsSL https://raw.githubusercontent.com/koc-Z3/Singularity/main/scripts/install.sh | bash
```

The command downloads the latest release, checks its SHA-256, copies `Singularity` to the `Applications` folder and opens it. A download with `curl` is not quarantined, so macOS does not stop the first launch. The script is in [scripts/install.sh](scripts/install.sh).

### Install from the DMG

macOS stops the first launch of an app from a downloaded DMG, because Apple does not notarise it. Do the steps that follow one time.

1. Download `Singularity-<version>.dmg` from the [Releases page](https://github.com/koc-Z3/Singularity/releases).
2. Open the DMG file.
3. Drag `Singularity` to the `Applications` folder.
4. Open `Singularity` from the `Applications` folder.
5. macOS shows the message "Apple could not verify Singularity is free of malware". Click **Done**.
6. Open **System Settings** > **Privacy & Security**.
7. Scroll down to **Security**. Find the message about Singularity.
8. Click **Open Anyway**.
9. Enter your password or use Touch ID.
10. Click **Open Anyway** again.

Singularity shows an icon in the menu bar. Singularity does not show an icon in the Dock.

> **Note:** The DMG also has a `Licenses` folder. It contains the license of Singularity and the licenses of the projects that Singularity uses.

## Give the permissions

macOS asks for each permission one time. You can change each permission later in **System Settings** > **Privacy & Security**.

| Permission | Why Singularity needs it | When macOS asks |
|---|---|---|
| Accessibility | The keyboard shortcut (⌘O by default) | At the first launch. **Settings** > **Shortcut Keys** shows if it is on. |
| Calendars | The next event in the top bar | When you turn on the calendar item |
| Location Services | The weather for your location | When you turn on the weather item with **Use my location** |
| Automation | **Jump to** an agent's terminal tab (Terminal, iTerm2) | The first time you click **Jump to** |

To turn on Accessibility:

1. Open the notch and click the gear icon.
2. Click **Shortcut Keys** > **Open System Settings**.
3. Turn on **Singularity**. If Singularity is not in the list, click **+** and select `/Applications/Singularity.app`.

The shortcut starts a few seconds after you turn on the permission. You do not have to open Singularity again.

> **Note:** Each release has an ad-hoc signature. For this reason, macOS sees each new version as a new app. After an update, turn on the permissions again. For Accessibility, remove Singularity from the list with **−**, then add it again with **+**.

## Connect your coding agents

At the first launch, Singularity asks: "Show your coding agents in the notch?"

- Click **Add Hooks** to connect the agents that are installed on your Mac.
- Click **Not Now** to keep your agents as they are. You can add the hooks later in **Settings** > **Agents**.

A hook is a small entry in an agent's settings. The agent runs the hook before it asks you something. Singularity changes only the files in this table:

| Agent | Files that Singularity changes |
|---|---|
| Claude Code | `~/.claude/settings.json` (entries in `hooks`). Only if the folder `~/.claude` exists. |
| Codex | `~/.codex/hooks.json`. Only if the folder `~/.codex` exists. |
| OpenCode | `~/.config/opencode/plugins/singularity.js` and `~/.config/opencode/opencode.json` |
| OpenClaw | `~/.openclaw/hooks/singularity-openclaw` and `~/.openclaw/openclaw.json` |
| Hermes | `~/.hermes/plugins/singularity` and the plugin list in the Hermes settings. Only if the folder `~/.hermes` exists. |

Singularity also copies its bridge program to `~/.singularity-app/bin/singularity-bridge`. Singularity keeps all hooks that it did not write.

How a request goes to the notch:

1. The agent runs the hook.
2. The hook starts `singularity-bridge`.
3. The bridge sends the request to Singularity.
4. You click a button in the notch.
5. The bridge gives your answer to the agent.

If Singularity is not open, the bridge stops at once. The agent then asks you in its own window, as usual.

## Use Singularity

### Open and close the notch

- Move the pointer onto the notch. The notch opens.
- Move the pointer away from the notch. The notch closes.
- Press **⌘O** to open or close the notch from any app.
- Click the menu bar icon and select **Open Notch**.
- Click the lock at the right end of the tab bar, or press **⌘L** while the notch is open, to keep the notch open. An orange "Locked" sign shows. Click the lock or press **⌘L** again to let the notch shrink. **⌘O** closes the notch and unlocks it.

### Terminal and browser tabs

<p align="center"><img src="docs/images/demo-browser.gif" width="720" alt="The notch opens, a click on the globe opens a browser tab, and an address is typed"></p>

- Click the terminal symbol in the tab bar to open a new terminal.
- Click the globe symbol to open a new browser tab. First, turn on **Browser tabs** in **Settings** > **Browser**.
- Click **×** on a tab to close it.
- Drag a file from the file shelf onto a terminal tab. The terminal types the path of the file.

### Answer an agent

<p align="center"><img src="docs/images/demo-permission.gif" width="720" alt="A permission request drops down below the closed notch; one click on Allow Once"></p>

When an agent needs you, a small panel opens below the notch. The full notch does not open, so the panel does not cover your work.

| Button | What it does |
|---|---|
| **Allow Once** | Allows this one request. |
| **Deny** | Refuses this request. |
| **Bypass** | Allows this request and all the later permission requests of this agent session. |
| **Ignore** | Gives no answer. The notch closes. The agent asks you in its own app or terminal. |
| **Jump to** _app_ | Opens the app or the terminal tab of the agent. |

For a question, click an option. To write your own answer, click **Other… type your own answer**, type the answer and click **Send**.

> **Caution:** An agent waits while its request is in the notch. The hook lets it wait up to 24 hours. Click **Ignore** if you want to answer in the agent's own window.

### Top bar

<p align="center"><img src="docs/images/top-bar.png" width="600" alt="Hold ⌘: dashed outlines show around the top-bar items"></p>

<p align="center"><img src="docs/images/demo-top-bar.gif" width="720" alt="Hold ⌘ and drag the battery to a new place in the top bar"></p>

- Hold **⌘** and drag an item to move it to a different position.
- Click the media item, the calendar item or the AI usage item to see more.
- If there is not sufficient space, Settings does not let you add more items.

## Keyboard shortcuts

| Shortcut | What it does | Where |
|---|---|---|
| **⌘O** | Opens or closes the notch. It also unlocks a locked notch. | In every app |
| **⌘L** | Locks the open notch, so it stays open. Press again to unlock. | While the notch is open |
| Hold **⌘** and drag | Moves an item of the top bar | In the top bar |
| **⌘**-click a bookmark | Opens the bookmark in a new browser tab | In a browser tab |

To change **⌘O** or **⌘L**, open the notch, click the gear icon and click **Shortcut Keys**. Click a shortcut and press the new keys. Press Esc to cancel. A shortcut must contain ⌘, ⌃ or ⌥. The shortcuts need the Accessibility permission.

## Customise Singularity

To open the settings, open the notch and click the gear icon.

| Settings page | What you can change |
|---|---|
| Notch Size | The width and the height of the closed and the open notch, the shadow and the corner radii. Singularity makes the open notch smaller if it is larger than a screen. |
| Notch Speed | Hover to expand, the open and close delays, the hover guard area and the animation speed. |
| Font Size | The terminal font size, the notch brightness and the text brightness. |
| Shortcut Keys | The shortcut that opens and closes the notch (⌘O by default) and the shortcut that locks the open notch (⌘L by default). |
| Display | The screen that shows the notch, and the reveal height for full-screen apps. |
| Browser | Browser tabs on or off, the appearance (System, Light, Dark), the bookmarks bar and the bookmark import from Chrome or Brave. |
| Top Bar | The items on each side and their order. Music in the closed notch and the file shelf. The weather (location, city, unit). AI usage (providers, order, cost lines). |
| Agents | The agent hooks (add or remove), finish alerts, the finish sound and Hermes approvals. How long a decision pop-up stays: 4 s by default, and 2 s after the pointer leaves it. |
| API Keys | Keys for features that come later. Singularity keeps them only in your macOS Keychain. |

## Privacy and network use

Singularity has no analytics and no tracking. Singularity connects to the internet only for the items in this list:

- **Weather** (off by default): Singularity sends your location (latitude and longitude) or the city name to [Open-Meteo](https://open-meteo.com/).
- **AI usage** (off by default): each provider plugin reads the login that the provider's own app or CLI keeps on your Mac. Then the plugin asks that provider for your usage.
- **Cost lines** (part of AI usage): Singularity runs [ccusage](https://github.com/ryoppippi/ccusage) 20.0.2 with `bunx`, `pnpm dlx`, `yarn dlx`, `npm exec` or `npx`. This downloads the ccusage package from the npm registry. ccusage reads the local logs of Claude Code and Codex. To stop this, turn off **Cost lines** in **Settings** > **Top Bar**.
- **Browser tabs** (off by default): the pages that you open.

Singularity keeps its data in these locations:

- Settings: the `io.github.koc-z3.singularity` preferences.
- Log and bridge: `~/.singularity-app/`
- AI usage data: `~/Library/Application Support/Singularity/usage`
- API keys: the macOS Keychain.

## Build Singularity from the source code

You need Xcode (tested with Xcode 27.2) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

1. Install XcodeGen:

   ```bash
   brew install xcodegen
   ```

2. Get the source code:

   ```bash
   git clone https://github.com/koc-Z3/Singularity.git
   ```

3. Go to the folder:

   ```bash
   cd Singularity
   ```

4. Make the Xcode project:

   ```bash
   xcodegen generate
   ```

5. Build the DMG:

   ```bash
   scripts/build-dmg.sh
   ```

The script builds one app for Apple silicon and Intel. It builds from a copy of the source code in `/tmp`, so the path of your home folder does not go into the app. It gives the app an ad-hoc signature. Before it makes the DMG, it stops if the app contains the path of your home folder, your name or your git email address. The DMG goes to the `build` folder.

To sign with a certificate, give its name or its SHA-1 value. A free Apple account can make an "Apple Development" certificate in Xcode (**Settings** > **Accounts** > **Manage Certificates**).

```bash
SINGULARITY_SIGN_IDENTITY="Apple Development: <name>" scripts/build-dmg.sh
```

> **Note:** A certificate contains the name and the email address of its Apple account. Everyone who has the app can read them. If the certificate that you select is revoked or expired, the script stops, because Gatekeeper would refuse the app.

If the build stops with "Metal Toolchain is missing", install it:

```bash
xcodebuild -downloadComponent MetalToolchain
```

To build and run the unit tests:

```bash
xcodebuild -project Singularity.xcodeproj -scheme SingularityHooksTest -configuration Debug -derivedDataPath build/dd build CODE_SIGNING_ALLOWED=NO
```

```bash
build/dd/Build/Products/Debug/SingularityHooksTest
```

## Project layout

```text
Singularity/
├── AA/                        The app's source code (Swift, SwiftUI)
│   ├── UsagePlugins/          Runs the OpenUsage provider plugins for the AI usage item
│   └── Assets.xcassets/       App icon and images
├── AA-Bridge/                 singularity-bridge: carries agent requests from the hooks to the app
├── AA-HooksTest/              The test suite (a command-line tool; prints PASS or FAIL per check)
├── AA-PTYTest/                Smoke tests for the terminal (SwiftTerm) layer
├── Singularity.xcodeproj/     Xcode project, made from project.yml by XcodeGen
├── project.yml                XcodeGen settings: targets, build settings, Info.plist and entitlements
├── scripts/
│   ├── build-dmg.sh           Builds the universal app and the DMG, with a privacy check
│   └── install.sh             The one-command installer
├── vendor/
│   ├── mediaremote-adapter/   Reads the song that plays (BSD-3-Clause)
│   └── openusage-0.6.28/      OpenUsage's provider plugins (MIT)
├── docs/images/               Screenshots, demo clips and the mascot for this README
├── marketing/
│   ├── logo/                  The icon and how it is made (make_icon.py)
│   └── launch-video/          The promo film: edit script, music score, treatment, recording log
├── LICENSE                    GPL-3.0
├── LICENSES/                  Licence texts of the projects that Singularity uses
├── THIRD_PARTY_LICENSES.md    What Singularity uses, and under which licence
├── PLAN.md                    The development plan and status log
├── RELEASE_CHECK.md           The release check and its results
└── *_PLAN.md, agent.md        Older plans and notes for AI coding agents
```

## Uninstall Singularity

1. Open the notch and click the gear icon.
2. Click **Agents** > **Remove Hooks**. Singularity removes its hooks and plugins from every agent. The name `singularity` stays in the Hermes plugin list. Remove it from the Hermes settings if necessary.
3. Click the menu bar icon and select **Quit Singularity**.
4. Move `Singularity.app` from the `Applications` folder to the Trash.
5. Optional: remove the data of Singularity:

   ```bash
   rm -rf ~/.singularity-app ~/Library/Application\ Support/Singularity
   ```

   ```bash
   defaults delete io.github.koc-z3.singularity
   ```

   ```bash
   rm -f ~/Library/Preferences/io.github.koc-z3.singularity.plist
   ```

6. Optional: remove Singularity from the lists in **System Settings** > **Privacy & Security**.

## Troubleshooting

| Problem | What to do |
|---|---|
| ⌘O does nothing. | Look at **Settings** > **Shortcut Keys** > **Accessibility**. If it is off, click **Open System Settings** and turn on Singularity. |
| macOS says that Singularity "is damaged". | The download is not complete, or the quarantine flag is wrong. Download the DMG again. If the problem continues, run `xattr -dr com.apple.quarantine /Applications/Singularity.app`. |
| An agent does not show in the notch. | Make sure that the hooks are on (**Settings** > **Agents**). Then start a new agent session. |
| An agent waits and the notch shows nothing. | Open the notch. If the request is not there, quit Singularity. The agent then asks in its own window. |
| The notch is not on your external screen. | Select the screen in **Settings** > **Display** > **Show notch on**. |
| The weather item shows no data. | Allow Location Services for Singularity, or type a city in **Settings** > **Top Bar**. |

## Known limits

- Apple does not notarise Singularity. The first launch needs **Open Anyway**.
- The media item uses MediaRemote, a private macOS framework, through mediaremote-adapter. A future macOS version can stop it. Music and Spotify then use AppleScript.
- The developer tested Singularity on macOS 26. The build supports macOS 14 and later, but nobody tested it on macOS 14 or 15.
- The developer tested the logic of the Intel build with Rosetta. Nobody tested the app on a real Intel Mac.

## Credits

Singularity uses code and ideas from these projects. Thank you to their authors.

| Project | License | What Singularity uses |
|---|---|---|
| [boring.notch](https://github.com/TheBoredTeam/boring.notch) | GPL-3.0 | The notch window, its shape, its sizes and the hover-to-open behaviour |
| [ping-island](https://github.com/erha19/ping-island) | Apache-2.0 | The bridge program, the hook protocol and the hook socket server |
| [OpenUsage](https://github.com/robinebers/openusage) 0.6.28 | MIT | The 17 provider plugins and the host JavaScript (unchanged). The plugin engine, rewritten in Swift. |
| [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) | BSD-3-Clause | The song that plays now |
| [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) | MIT | The terminal |
| [speaktype](https://github.com/karansinghgit/speaktype) | MIT | The keyboard-shortcut event tap |
| [ccusage](https://github.com/ryoppippi/ccusage) | MIT | The cost lines (Singularity runs it, but does not include it) |
| [Open-Meteo](https://open-meteo.com/) | CC BY 4.0 (data) | The weather data |

"OpenUsage" and its logo are trademarks of Robin Ebers. Singularity does not use them. Singularity is not related to OpenUsage, and OpenUsage does not endorse Singularity.
Claude, Codex, OpenCode, OpenClaw, Hermes and the provider marks belong to their owners. Singularity is not related to these companies.

## License

Singularity is free software under the [GNU General Public License v3.0](LICENSE). Singularity uses this license because it contains code from boring.notch (GPL-3.0).

The licenses and the notices of the other projects are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) and in the [LICENSES](LICENSES) folder.
