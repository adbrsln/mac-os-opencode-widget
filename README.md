# OpenCode Tracker

A macOS menu bar app that tracks your [OpenCode](https://opencode.ai) usage — sessions, tokens, cost, and model breakdown — at a glance.

## Quick start

```bash
open /path/to/OpenCodeTracker.app
```

To rebuild from source:

```bash
bash build-app.sh
```

## What it does

The app lives in your menu bar and shows today's OpenCode cost. Click it to see a detailed breakdown:

```
Menu bar:           $0.03                          ← always visible
                    ─────
Popover on click:   ┌─────────────────────────┐
                    │ OpenCode Tracker    ⚙ 🔄 │
                    │──────────────────────────│
                    │ TODAY                    │
                    │ Sessions          8      │
                    │ Input         379K tok   │
                    │ Output         49K tok   │
                    │ Cache read   2.3M tok    │
                    │ Cost          $0.50      │
                    │                          │
                    │ THIS WEEK                │
                    │ Sessions          16     │
                    │ Total cost      $0.89    │
                    │ Avg / session  1.7M tok  │
                    │                          │
                    │ MODELS                   │
                    │ ██████████ deepseek-v4-  │
                    │           flash          │
                    │           8 msg / $0.26  │
                    │ ██████ deepseek-v4-pro   │
                    │           4 msg / $0.57  │
                    │ ───────────────────────  │
                    │ Refreshed 2m ago Refresh │
                    └─────────────────────────┘
```

### Display modes

| Format | Menu bar shows | Good for |
|--------|---------------|----------|
| Compact | `8 / 428K / $0.50` | Dense, glanceable |
| Text | `8 sessions · $0.50` | Calm, readable |
| Cost only | `$0.50` | Ultra-minimal |

## Requirements

- macOS 14.0 or later
- [OpenCode](https://opencode.ai) CLI installed (`which opencode`)

## How it works

The app queries the OpenCode SQLite database at `~/.local/share/opencode/opencode.db` using the CLI:

```bash
opencode db "<sql>" --format json
```

Three queries run on each refresh:

| Query | What it returns |
|---|---|
| Today stats | Sessions, input/output/cache tokens, cost for today |
| Week stats | Sessions, total cost, avg tokens for last 7 days |
| Model breakdown | Per-model sessions, tokens, cost for today (grouped by model ID) |

Data is refreshed every 5 minutes by default. No network calls — everything is local.

### Models

The `model` column in OpenCode's database stores JSON objects like:

```json
{"id":"deepseek-v4-flash","providerID":"opencode-go","variant":"default"}
```

The app parses this JSON and displays clean model names (`deepseek-v4-flash`). Models with the same ID but different variants are automatically merged into a single row.

## Customization

Click the gear icon in the popover to open settings:

| Setting | Options |
|---------|---------|
| Menu bar format | Compact / Text / Cost only |
| Refresh interval | 1 min / 5 min / 15 min / 30 min |

Settings persist across restarts via `UserDefaults`.

## Launch at login

1. Open **System Settings** > **General** > **Login Items & Extensions**
2. Click **+** under "Open at Login"
3. Select `OpenCodeTracker.app`

## Privacy

- No network requests — reads only the local OpenCode database
- No analytics, no tracking, no data sent anywhere
- Source code is fully visible in this repository

## Build from source

```bash
# Requirements: Xcode Command Line Tools (xcode-select --install)

# Debug build
swift build

# or build + create .app bundle
bash build-app.sh
```

The build script produces `OpenCodeTracker.app` with `LSUIElement = true` (no dock icon).

## File structure

```
OpenCodeTracker/
├── Package.swift              Swift Package Manager manifest (macOS 14 target)
├── build-app.sh               Builds release + creates .app bundle
├── OpenCodeTracker.app/       Runnable application bundle
└── Sources/OpenCodeTracker/
    ├── App.swift              @main entry point, MenuBarExtra scene, LSUIElement
    ├── StatsModels.swift      Codable structs (TodayStats, ModelStats, WeekStats),
    │                          ModelInfo JSON parser, number formatters
    ├── StatsProvider.swift    @Observable class, finds opencode binary,
    │                          runs DB queries, timer-based polling, re-groups models
    ├── MenuBarView.swift      Compact menu bar label, 3 display format variants
    └── DetailView.swift       Popover content (today/week/models breakdown,
                               bar charts, settings panel)
```

## License

MIT
