# Singularity Third-Party Licenses

Singularity incorporates code from the following third-party projects. The full license texts are in the
[`LICENSES/`](LICENSES) folder (and in the `Licenses` folder of the DMG). Singularity itself is GPL-3.0 ([`LICENSE`](LICENSE)).

| Project | License file |
|---|---|
| boring.notch | [`LICENSE`](LICENSE) (GPL-3.0, the same text) |
| mediaremote-adapter | [`LICENSES/mediaremote-adapter-BSD-3-Clause.txt`](LICENSES/mediaremote-adapter-BSD-3-Clause.txt) |
| OpenUsage | [`LICENSES/OpenUsage-MIT.txt`](LICENSES/OpenUsage-MIT.txt) |
| ping-island | [`LICENSES/ping-island-Apache-2.0.txt`](LICENSES/ping-island-Apache-2.0.txt), [`LICENSES/ping-island-NOTICE.txt`](LICENSES/ping-island-NOTICE.txt) |
| speaktype | [`LICENSES/speaktype-MIT.txt`](LICENSES/speaktype-MIT.txt) |
| SwiftTerm | [`LICENSES/SwiftTerm-MIT.txt`](LICENSES/SwiftTerm-MIT.txt) |
| ccusage (run, not bundled) | [`LICENSES/ccusage-MIT.txt`](LICENSES/ccusage-MIT.txt) |

## boring.notch (GPL-3.0)

- Source: https://github.com/TheBoredTeam/boring.notch
- License: GPL-3.0 (see LICENSE file)
- Used in: AA/NotchView.swift, AA/NotchViewModel.swift, AA/NotchWindowController.swift,
  AA/NotchWindow.swift, AA/NotchShape.swift
- Status: Full copy of relevant source files (not linked). The `BoringNotchWindow`,
  `BoringViewModel`, `ContentView`, `BoringHeader`, `NotchShape`, and `NotchLayout`
  patterns are ported from boring.notch with adaptations for Singularity's simpler
  scope (no music/calendar/camera/webcam features — only the notch UI shell,
  hover-to-expand, and full-screen hiding).
- Excluded: `NotchSpaceManager` (private CGSSpace API) and `BoringNotchSkyLightWindow`
  (private SkyLight framework) are NOT used; Singularity stays on public NSPanel APIs.

## mediaremote-adapter (BSD-3-Clause)

- Source: https://github.com/ungive/mediaremote-adapter, tag v0.9.0 (commit `2ef957c`)
- Local path: `vendor/mediaremote-adapter/` (source vendored, reviewed 2026-11-25;
  `.vscode/` and `scripts/` dropped)
- License: BSD-3-Clause, Copyright (c) 2025 Jonas van den Berg
  (`vendor/mediaremote-adapter/LICENSE`)
- Used for: the notch's now-playing item (PLAN.md §10), the same approach as
  boring.notch. Built from source as the `MediaRemoteAdapter` framework target and run
  through `/usr/bin/perl` with `mediaremote-adapter.pl`.

## OpenUsage (MIT)

- Source: https://github.com/robinebers/openusage, tag v0.6.28; License: MIT,
  Copyright (c) 2026 Robin Ebers (`vendor/openusage-0.6.28/LICENSE`)
- Vendored unchanged: the 17 provider plugins (`vendor/openusage-0.6.28/plugins/`) and the host
  JavaScript from `src-tauri/src/plugin_engine/host_api.rs` (`vendor/openusage-0.6.28/host-js/`).
- Ported to Swift: the plugin engine (`AA/UsagePlugins/`: manifest/output model, host API incl.
  ccusage and language-server discovery, runtime) and the panel's formatting rules (PLAN.md §30–31).
- ccusage (https://github.com/ryoppippi/ccusage, MIT) is not bundled: like OpenUsage, Singularity runs
  `ccusage@20.0.2` through bunx / pnpm / yarn / npm / npx when "Cost lines" is on.
- Trademark: "OpenUsage" and its logo are Robin Ebers' trademarks and are not used by Singularity; the
  feature is called "AI usage" and is not affiliated with or endorsed by OpenUsage. Provider icons
  are the plugins' own `icon.svg` files; the marks belong to their companies.

## Open-Meteo (data, CC BY 4.0)

- Source: https://open-meteo.com/ — forecast and geocoding APIs, no API key
- License: weather data under CC BY 4.0; the API is free for non-commercial use
- Used in: AA/WeatherData.swift, AA/WeatherMonitor.swift (PLAN.md §27). Attribution is
  shown in Settings → Top Bar ("Weather data by Open-Meteo.com").

## ping-island (Apache-2.0)

Hooks slice A vendors (stripped): `IslandBridge/main.swift` → `AA-Bridge/main.swift`, `IslandShared/Models.swift` (JSONValue) → `AA/BridgeProtocol.swift`, HookSocketServer response-routing pattern → `AA/HookSocketServer.swift`.

- Source: https://github.com/erha19/ping-island
- License: Apache-2.0
- Used in: Slice 1–6 vendored files (notch panel, geometry, screen metrics,
  shape, fullscreen detector). V1 implementation only — superseded by boring.notch
  V2 in current development.
- Status: Files remain in the codebase but the V2 port replaces their UI
  behavior. The Apache-2.0 attribution and original copyright headers are
  preserved in each file per Apache-2.0 §4.

## speaktype (MIT)

- Source: https://github.com/karansinghgit/speaktype
- License: MIT
- Used in: AA/AppDelegate.swift — the suppressing CGEvent-tap hotkey pattern and
  the terminal-app exclusion list. Original MIT copyright retained in the file.
  The mic pipeline (`AudioRecordingService.swift`) and the recording
  notification names were removed with voice input on 2026-11-17.

## SwiftTerm (MIT)

- Source: https://github.com/migueldeicaza/SwiftTerm
- License: MIT
- Status: SwiftPM dependency (pinned 1.13.0). Renders the terminal tabs inside
  the expanded notch and runs their shells (`LocalProcess`).
