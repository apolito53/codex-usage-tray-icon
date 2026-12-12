# Codebase Index

## Android account meter

- [Android setup, build and device checks](android/README.md) covers the phone sign-in and the numeric notification.
- `android/app/` contains the Kotlin screen, notification, refresh job, Android HTTPS transport and encrypted vault.
- `android/native/src/account.rs` runs the pinned Codex device login, token lifecycle and passive weekly allowance read.
- [Original Android spike](docs/android-phase-0.md) records the notification preview and separate offline native lab.

## Entry points

- `src/Program.cs` - single-instance WinForms startup.
- `src/TrayApplicationContext.cs` - notification icon, menu, refresh timer, and
  user-facing state.
- `linux/codex_usage_tray.py` - Ubuntu GTK/AppIndicator host,
  Codex CLI protocol client, NVM-aware path resolution, XDG autostart, and
  dynamic SVG tray icons.
- `linux/codex_usage_history.py` - private SQLite samples, 90-day retention,
  continuity checks, local-calendar buckets, and elapsed-time burn rates.
- `linux/codex_usage_chart.py` - lazy GTK/Cairo allowance-cycle and Today
  charts, burn rates, cumulative usage, remaining balances, and day drill-down.

## Usage path

- `src/CodexPathResolver.cs` - finds the mutable local Codex CLI installation.
- `src/CodexUsageClient.cs` - starts `codex app-server`, performs the JSON
  request handshake, retains short and weekly quota windows, and optionally
  reads account-plan information to choose the Plus-specific display.
- `src/UsageSnapshot.cs` and `src/UsageWindowSnapshot.cs` - UI-facing usage
  model and optional independent quota-window readings.
- `src/ResetCreditSnapshot.cs` - read-only expiry data for one available reset
  credit; intentionally excludes opaque redemption identifiers.
- `src/CodexNavigation.cs` - opens Codex's supported Settings deep link, uses
  Windows accessibility to select **Usage & billing**, and scrolls the reset
  expiry list into view without invoking reset controls.

## Windows integration

- `src/TrayIconRenderer.cs` - renders the readable circular percent icon for
  Pro and the selected five-hour/weekly Plus allowance, with offline badge.
- `src/TrayWindowPreference.cs` - persists only the Windows icon-window choice
  in the user's LocalAppData directory; Ubuntu uses an XDG config file.
- `src/StartupRegistration.cs` - manages the current-user Run registry value.
- `src/AppLog.cs` - bounded local diagnostic logging without raw server
  payloads or credentials.
- `install.ps1` - checks for redirected writes and restores the previous
  executable if a replacement cannot start.
- `start.ps1`, `scripts/StartDesktopTray.ps1` and `scripts/DesktopLaunch.cs` -
  resolve the physical executable and verify an independent tray in the
  current Explorer session before updating the desktop startup key.

## Common commands

Ubuntu:

```bash
python3 -m unittest discover -s tests -v
./linux/codex_usage_tray.py --check
./install.sh
./uninstall.sh
# Optional real GTK rendering check; uses synthetic data and a desktop display:
python3 tests/smoke_charts.py /tmp/codex-chart-smoke
```

Run the Windows checks in Windows PowerShell 5.1. The startup tests use
temporary files and simulate Explorer, processes and the registry. The
credits test exercises the built tray's usage parser, icons and menus.

```powershell
.\build.ps1
.\tests\test_windows_credits.ps1
.\tests\test_windows_startup.ps1
```

Run `.\install.ps1` for a live [Windows installation or repair](README.md#install-on-windows).
Run `.\uninstall.ps1` to [remove the tray](README.md#uninstall).

## Sharp edges

- The Codex app-server protocol is currently experimental. Keep raw protocol
  parsing isolated in `CodexUsageClient.cs` and the corresponding protocol
  section of `linux/codex_usage_tray.py`.
- Ubuntu desktop autostart does not reliably inherit interactive-shell PATH
  changes. The Linux resolver explicitly discovers NVM-managed Codex installs
  and prepends the matching Node bin directory before starting the app server.
- Ubuntu uses AppIndicator, whose normal interaction is the tray menu rather
  than WinForms-style left-click balloons and hover text.
- `NotifyIcon.Text` is limited to 63 characters on .NET Framework.
- A failed refresh keeps the last successful snapshot in memory, labels it
  stale/offline, and retries after one minute with a two- then five-minute
  backoff. A fresh process with no successful snapshot still shows the hard
  unavailable state.
- Ubuntu polls every minute and records only successful readings. Restart,
  recovery, reset/window changes, counter decreases, and long gaps prevent
  delta calculation across an unobserved interval. Keep missing data distinct
  from observed zero usage, and retain fractional readings for history even
  though the tray icon displays an integer.
- Chart rates are labeled `% of allowance/min` and use actual observed time.
  Cumulative totals sum observed increases. Remaining balances use the latest
  sample per interval and a fixed 0–100% scale, including baseline/reset samples.
- Allowance cycles follow reported reset deadlines. Counter resets without a
  new deadline start a fresh window at the first reset reading. Outages and
  restarts do not create cycles; historical day views are clipped to their cycle.
- Linux installation copies the chart/history modules to the XDG data
  directory. Normal uninstall preserves the database; `--purge-history`
  removes it separately from diagnostic logs.
- `tests/test_history.py` covers persistence, gaps, resets, actual elapsed-time
  rates, midnight/DST, and retention. `tests/test_chart.py` covers navigation,
  independent chart modes, missing data, and axis scaling without GTK.
- Windows may initially place a new tray icon in the notification overflow.
- Codex does not currently expose its usage page as an external deep link, so
  the final navigation step relies on English Windows accessibility labels and
  degrades to the base Settings page if those labels change.
- The project intentionally targets the Windows-provided C# 5 compiler, so do
  not introduce newer language syntax without changing the build foundation.
