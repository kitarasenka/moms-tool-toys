# Mom's Tool Toys

One repo, independent macOS tools — no shared code, each builds on its own:

- `wifimom/` — WifiMom, home Wi-Fi monitor (Node, no deps, + WKWebView app). Details: `wifimom/CLAUDE.md`.
- `perfmom/` — PerfMom, SwiftUI performance/process monitor (SwiftPM, macOS 14+). Details: `perfmom/README.md`.
- `cleanermom/` — CleanerMom, SwiftUI Mac cleaner (SwiftPM, macOS 14+; CleanMyMac-like). Details:
  `cleanermom/README.md`. Deletes files — keep every removal inside a known root (`Cleaner.isSafe`),
  user files go to Trash, and run `swift run CleanerMom --selftest-clean` after touching `Junk.swift`.
  Never read other apps' `~/Library/Containers` without Full Disk Access (triggers TCC prompts).
- `diskmom/` (DiskMom: disk map sunburst, duplicates, volumes), `privacymom/` (PrivacyMom: TCC.db
  permissions + `tccutil reset`, camera/mic indicators, browser history/cookie cleanup, Wi-Fi networks),
  `batterymom/` (BatteryMom: IOKit battery, history, per-app energy, peripherals, menu bar),
  `clipmom/` (ClipMom: clipboard history, ⇧⌘V panel, menu bar), `helpmom/` (HelpMom: Mac report for a
  helper, FaceTime/Messages/Telegram helpers, cheat-sheets that open sibling tools), `safetymom/` (SafetyMom:
  security traffic light, browser notification spam + extensions, proxy/DNS/hosts/profiles), `keymom/`
  (KeyMom: fix wrong-layout text ЙЦУКЕН↔QWERTY by ⇧⌘Space via AX/⌘C⌘V, RU/EN + Caps Lock indicator),
  `desktopmom/` (DesktopMom: screenshots into month folders, stale installers in Downloads, undo log),
  `timemom/` (TimeMom: floating work timer panel, colored goal bar, IOPM no-sleep while counting, history by day,
  login item) — same SwiftPM layout as cleanermom,
  each with `--selftest` (sandboxed; never touches real user data or `NSPasteboard.general`). Details in
  each `README.md`.
- `launcher/` — «Mom's Tool Toys.app», single-file SwiftUI launcher. Knows tools only by bundle id
  (`tools` in `main.swift`: `local.wifimom`, `local.perfmon.app`, `local.cleanermom`, `local.diskmom`,
  `local.privacymom`, `local.batterymom`, `local.clipmom`, `local.helpmom`, `local.safetymom`, `local.keymom`,
  `local.desktopmom`, `local.timemom` — PerfMom kept its pre-rename id so settings and the
  System Events permission survive) — adding a tool = new entry there +
  its icon copied in `launcher/install.sh`. Root `./install.sh` installs all of them into /Applications.
  Releases: `scripts/release.sh` (CI: `.github/workflows/release.yml`) builds all of them universal, embeds the
  tools in `Mom's Tool Toys.app/Contents/Helpers`, signs inside-out (Developer ID + one notarization when a
  cert/secrets exist, else ad-hoc) → `dist/MomsToolToys.zip` with just the launcher. The launcher runs embedded
  tools directly, copies them into /Applications by a per-tool switch (removal → Trash, only when an embedded copy
  exists), saves standalone copies anywhere, offers «Обновить» for older copies and to move itself into /Applications.
  `get.sh` installs that launcher by one `curl … | bash`. A new tool goes into `tools` (with its `app` name), both
  `install.sh` and `scripts/release.sh`. Build scripts honor `MOM_UNIVERSAL=1` (arm64+x86_64) and `MOM_RELEASE=1` (no local cert).

`docs/` — лендинг для GitHub Pages (`docs/index.html`, один файл без зависимостей; интерактивные демо-окна
на выдуманных данных, иконки в `docs/img/` — копии 256 px). Новый инструмент или раздел — добавить его в `TOOLS` там же.

App icons are 1024×1024 PNGs (`wifimom/app/icon.png`, `perfmom/Resources/AppIcon.png`,
`<tool>/Resources/AppIcon.png` for the SwiftPM tools, `launcher/icon.png`); build scripts turn them into .icns each build.

Run commands from the tool's own folder (`cd perfmom && swift build`, `cd wifimom && node wifimom.mjs`).
Paths baked outside the repo: `~/.local/bin/wifimom` symlink and WifiMom.app's Info.plist point at
`wifimom/wifimom.mjs` — rerun `wifimom/app/install.sh` and re-link after moving the repo.

SwiftUI pitfall shared by all tools: a VStack with a List/ScrollView/Table in a NavigationSplitView detail
can get unbounded height and slide the whole window content off-screen — wrap such screens in
`.fillAvailable()` (GeometryReader-sized frame); don't use HSplitView with Lists.
