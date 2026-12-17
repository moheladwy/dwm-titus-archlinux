---
title: Control Center
description: Use the dwm-titus Control Center for system health, quick actions, appearance, defaults, startup apps, and panel widgets.
navLabel: Control Center
eyebrow: Everyday controls
---

# Control Center

The Control Center is a single-card anchored Quickshell menu for launching
applications, panel settings, system health, quick actions, appearance
settings, power management, and keybind discovery.

**Open or close:** <kbd>Super</kbd> + <kbd>F1</kbd>, or run `dwm-controlcenter`
from a terminal. <kbd>Esc</kbd> or a click outside the card also closes it.

The popup opens from the panel logo. Applications, Power, Settings, System
Health, Keybinds, and System Info are available directly from the main menu.
Bar Widgets, Quick Actions, Appearance, and Power Settings replace the menu
contents in the same card and provide a Back control. Press <kbd>Esc</kbd> or
click outside the card to close it from any page.

The **Settings** row in the main menu opens the unified Settings application
directly. Settings has editable Displays, Input, Network, Bluetooth, Audio,
Power, Defaults, Appearance, and System pages, with section search and
keyboard/mouse navigation. It can also be opened with `dwm-settings open`.

---

## Network Popover

The panel network indicator opens a Quickshell network popover. It shows active
NetworkManager connections, scans visible Wi-Fi networks, and connects to open
or WPA personal networks directly. Successful Wi-Fi connections are saved as
NetworkManager profiles, so they reconnect normally in later sessions.

To join a network that does not broadcast its name, use **Hidden network...**
at the end of the Wi-Fi list. Enter the network name, pick WPA2 Personal, WPA3
Personal, WEP, or Open, choose the Wi-Fi device when there is more than one,
and enter the password. The new profile is saved with hidden-network probing
enabled, so it reconnects like any other saved network. A wrong password or
name removes the new profile again and reopens the form with the reason.

Enterprise (802.1X) Wi-Fi and advanced settings open `nm-connection-editor`
(Edit Connections).

## Bluetooth Popover

The panel Bluetooth indicator opens a compact device manager. It can power the
adapter on or off, scan for devices, pair and trust a new device, connect a
paired device, and disconnect a connected device through `bluetoothctl`.

## Panel Widgets

The Bar Widgets page can show or hide the workspace, volume, Bluetooth,
network, power, and keyboard layout widgets. The keyboard layout pill only
appears when two or more layouts are set (Settings > Input). Those choices are stored in the project-owned
`~/.config/dwm-titus/panel-widgets.conf` state and apply to every monitor and
future Quickshell session. The Clock seconds row adds seconds to the panel
clock; it is off by default. Settings Appearance exposes the same shared
controls; its **Show all widgets** button turns every widget back on and
leaves the clock seconds setting as it is. The redesigned panel retains the
active-window title, status segments, and system tray, and shows all nine dwm
tags (workspaces). Hovering icon-only panel controls displays a text tooltip.
The optional Calendar, Weather, and Agent Pulse widgets are off by default;
see [Agent Pulse](#agent-pulse) below. After a panel restart, the tray runs `dwm-quickshell-tray resync` once to
re-register icons that applications still publish. The volume widget shows the
real output volume, including values above 100%, while volume sliders set
0-100%.

## Agent Pulse

Agent Pulse shows Claude Code and Codex in the panel. Turn it on in Bar Widgets
or Settings > Appearance > Panel widgets. Its pill sits left of the
notification bell: the Codex mark, how much is left of the closest 5-hour
limit (or weekly one) of the two agents, and a badge with every session waiting for you (red while
one waits for an approval). The mark breathes while an agent works and shakes
when a session finishes or needs you. Left click opens the panel (on the agent
that needs you, if one does), right click jumps to the session that has
waited longest, and middle click refreshes. Set `"barStyle": "split"` for one
pill per agent, each with its own mark.

The panel has a tab for each agent. Under each agent's name is the account its
CLI is signed in as (name, email, and organization); the bar tooltip and the
Setup sign-in line show it too. Under that, a summary strip shows the
session ring, time to the reset with your pace, the weekly limit, today's
spend (Claude) or tokens (Codex), and sessions waiting. Then five tabs:

- **Live**: every running session, waiting ones first, with what it is doing
  now, the model, permission mode, branch, tokens, cost (Claude), context and
  the last 30 minutes of activity. Click a row to jump to its terminal; hover
  for copy ID, open folder, open in editor, pin, and new session.
- **Usage**: each limit as a meter of what is left, with an even-pace mark,
  the pace, a forecast, and the time to reset. Limits everywhere read as what
  is left; set `"showRemaining": false` to show what is used instead.
- **Stats**: today, 7 days and 30 days, a 7-day chart, projects, and models.
- **History**: search the last 30 days and resume a session in a terminal.
- **Setup**: CLI version, sign-in, alert sounds, plugins, skills and MCP
  servers.

Keys in the panel: `1`-`5` and Tab switch tabs, `[` and `]` switch agents,
arrows and Enter pick a session, `n` opens the prompt launcher, `r` refreshes,
`/` searches history, and Escape closes. Alerts appear as cards under the
panel and in the bell's log (`~/.local/state/agent-pulse/alerts.json`).

Agent Pulse reads `~/.claude` and `~/.codex` and never changes them. Claude
limits come from Anthropic's usage endpoint at most every 5 minutes, with
the token Claude Code stores; Codex limits come from the same account endpoint
Codex's `/status` uses, every 2 minutes, with the token Codex stores (they are
shared with ChatGPT). If that cannot be reached, the panel shows Codex's last
local record and says so. Codex has no cost estimates,
and its sessions show as working or waiting (Codex does not record approval
prompts). Settings are in `~/.config/dwm-titus/agent-pulse.json`, for example
`{"barWindow": "weekly", "codexTab": false}`; the keys are listed in
`docs/AGENT-PULSE.md`. From a terminal:

```sh
qs_ipc() { quickshell ipc --path "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml" call agentpulse "$@"; }
qs_ipc toggle
qs_ipc openTab codex:usage
qs_ipc cycleWaiting
qs_ipc status
```

The panel, popovers, and control-center cards use fully opaque colors. Their
palette follows the active theme in `themes.toml` and updates when that file is
changed.

## Update Center

The update icon beside the clock opens the Update Center. It lists system
packages (labeled with your distribution name, such as "Arch Linux"), the
managed desktop, and optional Flatpak and mise providers. An AUR row appears
only when `paru` or `yay` is already installed. Expand a row to inspect its
updates, then choose **Update** to run that provider in a terminal.

The system update first checks the Arch Linux news feed and asks you to
continue past unread items, then runs an interactive `sudo pacman -Syu` with
pacman's own prompts and no `--noconfirm`. AUR updates run `paru -Sua` or
`yay -Sua` as your user, never as root. Settings > System **Open system
update** opens the same system terminal. See
[Desktop updates](https://github.com/moheladwy/dwm-titus-archlinux/blob/main/docs/DESKTOP-UPDATES.md)
for recovery and the full update contract.

---

## Modules

### System Health

System Health opens as a separate full-screen dashboard on the current
monitor. It starts two read-only scans: session checks run immediately, and a
privileged scan completes current-boot journal, kernel, system-service, and
drive checks. If cached or `NOPASSWD` sudo access is available, the scan runs
without a prompt. Otherwise the running polkit agent requests graphical
authorization. Cancelling the prompt leaves a partial report and marks its
coverage as incomplete.

The dashboard groups checks into:

- Boot and kernel errors from `journalctl`, with `dmesg` as a fallback
- Failed user and system services, one service per row
- Memory, pressure, load, swap, filesystem space, and inode use; firmware
  variable storage (`efivarfs`) is reported as information rather than as a
  cleanable disk error
- Local routing, resolver, and NetworkManager state
- X11, D-Bus, dwm, Quickshell, Picom, audio, and managed configuration
- Required commands, libraries, terminals, and package-database consistency
- Available battery, thermal, and SMART drive-health data

Use **Issues Only** to hide passing checks. Expand any card to see bounded
evidence; the dashboard counts the complete matching log set even when only a
sample is displayed. It does not contact an external service to test Internet
connectivity and does not scan previous boots.

Boot-journal and kernel-error cards with matching entries include **Copy** and
**Export**. Copy sends the card's readable bounded evidence to the X11
clipboard with `xclip`. Export saves the same content in the user's home
directory as a private timestamped file, such as
`boot2026-07-09-143000.txt` or `kernel-errors2026-07-09-143000.txt`. Existing
files are never overwritten.

Repair buttons always require confirmation. Each failed service row offers
Start, Stop, Restart, Disable, and Enable. User units are managed with
`systemctl --user`; system units request administrator authorization through
polkit. An action is accepted only while that exact service remains failed.
The dashboard can also restart known desktop/audio components, launch the
interactive dependency installer, restart NetworkManager or Bluetooth, and
repair the detected time-synchronization provider.

Installing the health helper in a root-owned system path remains recommended:

```bash
make
sudo make install-system
```

The managed copy under `~/.local/share/dwm-titus` is never elevated itself. If
the installed helper is unavailable, cached or `NOPASSWD` sudo can still run
the validated root-owned system commands. Polkit authorization requires the
root-owned installed helper.

### Quick Actions

| Action | Description |
|--------|-------------|
| Restart Picom | Kill and relaunch the compositor |
| Restart Quickshell | Reload the managed Quickshell shell |
| Reload Wallpaper | Randomize from `~/Pictures/backgrounds/` |
| Restart NetworkManager | `sudo systemctl restart NetworkManager` in a terminal |
| Check Dependencies | Opens `check-deps.sh` in an interactive tiled terminal to verify and repair packages |
| Self-Heal | Runs the configured self-heal script (`DWM_SELF_HEAL_SCRIPT`, `~/.config/dwm-titus/self-heal.path`, or `dwm-self-heal`) in a terminal |
| Wallpaper Folder | Open `~/Pictures/backgrounds/` in the file manager |
| GTK Settings | Launch `nwg-look` for GTK theming; shown only when `nwg-look` is installed |

### Appearance

The Appearance page lists every theme defined in `themes.toml`, with the active
one marked. Click a theme to apply it. The page then reports "Theme applied:
NAME" or "Theme change failed:" followed by the reason. Wallpaper and GTK
actions are under Quick Actions.

### Power Settings

The Power Settings card retains the existing persisted screen-DPMS and
auto-lock controls. Each feature can be enabled or disabled and assigned a
5-minute, 10-minute, 15-minute, 30-minute, or 1-hour timeout.

The full Settings Power page also shows battery, external-power, profile,
suspend, and lid capabilities. Its Lock, Log Out, Suspend, Reboot, and Shutdown
buttons use the same shared root QML action model and confirmation policy as
the panel Power menu. Denied or failed actions remain attributed to the
surface that requested them.

### Defaults and Startup Applications

Settings -> Defaults manages browser, terminal, file-manager, and selected MIME
handlers through versioned XDG records. Restore Previous is offered only while
the recovery image still matches the state written by the last action.

File-type choices include installed handlers such as sxiv and Feh even when
their desktop entries use `NoDisplay=true` to stay out of launcher menus.
Disabled entries and handlers whose executables are missing remain excluded.

The same page lists effective XDG autostart entries and their vendor or user
origin. Enable, disable, and reset create or update user overrides for the next
login; vendor desktop files are never edited. Changes to the locker,
compositor, or polkit agent require explicit confirmation.

### Keybind Viewer

Displays all bindings from `hotkeys.toml` in a searchable Quickshell list. Same
as pressing <kbd>Super</kbd> + <kbd>/</kbd>.

---

## Running from Terminal

```bash
dwm-controlcenter
```

The script is a compatibility wrapper around the Quickshell IPC target:

```bash
quickshell ipc --path "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml" call controlcenter toggle
```

It falls back to
`${XDG_DATA_HOME:-$HOME/.local/share}/dwm-titus/config/quickshell/shell.qml`
only when the configuration-directory copy is missing.

Open or refresh System Health directly through its IPC target:

```bash
quickshell ipc --path "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml" call systemhealth open
quickshell ipc --path "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml" call systemhealth refresh
```

The diagnostic helper can also produce its structured snapshot in a terminal:

```bash
dwm-system-health scan-user
```
