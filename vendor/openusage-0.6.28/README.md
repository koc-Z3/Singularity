# OpenUsage 0.6.28 plugins (vendored)

From https://github.com/robinebers/openusage at tag `v0.6.28` (MIT, see LICENSE;
Copyright (c) 2026 Robin Ebers). Used by Singularity's AI usage item (PLAN.md §30).

- `plugins/<id>/` — the provider plugins, unchanged (`plugin.js`, `plugin.json`, `icon.svg`).
- `host-js/` — the JavaScript the OpenUsage host evaluates before a plugin, copied verbatim
  from `src-tauri/src/plugin_engine/host_api.rs`: `http-request.js` (`patch_http_wrapper`),
  `ls-wrapper.js`, `ccusage-wrapper.js`, `utils.js` (`inject_utils`).

"OpenUsage" and its logo are trademarks of Robin Ebers and are not used by Singularity
(see their TRADEMARK.md). Singularity is not affiliated with or endorsed by OpenUsage.
