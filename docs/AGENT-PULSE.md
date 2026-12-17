# Agent Pulse

Agent Pulse is an optional panel widget for Claude Code and Codex. It is a
port of the Omarchy plugin Claude Pulse by iammhador (MIT, version 1.5.0) to
the dwm-titus panel, extended so that both agents are shown at once, each in
its own tab. The license and attribution are in
`config/quickshell/agentpulse/NOTICE`.

## Layout

- `config/quickshell/agentpulse/AgentPulseModel.qml`: settings, panel state,
  pins, the alert log and cards, sounds, actions, and the `agentpulse` IPC
  target.
- `AgentPulseProvider.qml`: one instance per agent (Claude, Codex): its data,
  palette, helper processes and alert detection.
- `AgentPulseBarItem.qml`: the bar pill in `DwmPanel`, left of the
  notification bell (one pill with the Codex mark, or one per agent).
- `AgentPulseWindow.qml`: the panel (agent tabs, header, summary strip,
  launcher, Live / Usage / Stats / History / Setup, alert log).
- `AgentPulseCards.qml`: alert cards under the panel.
- `PulseModel.js`: pure logic (pace, forecast, alerts, colours, formatting),
  tested by `tests/test-agent-pulse-model.js` under Node.
- `scripts/dwm-quickshell-agent-pulse`: the Python helper (standard library
  only). `<provider> watch` streams sessions and jobs as JSON lines while the
  widget is on; the other commands print one JSON document each.

The helpers run only while the widget is switched on (or while the panel is
opened from IPC). Sessions come from one long-running `watch` helper that
prints only when something changed, so there is no process launch per poll.

## Data sources

| | Claude Code | Codex |
|---|---|---|
| Live sessions | `~/.claude/sessions/*.json` and the session transcript | `codex` processes in `/proc` and the rollout each one writes |
| Status | registry `busy` / `waiting` (approval, question, plan) | `task_started` / `task_complete` in the rollout |
| Limits | `api.anthropic.com/api/oauth/usage` (at most every 5 minutes, honours `Retry-After`) | `chatgpt.com/backend-api/wham/usage`, the endpoint behind Codex's `/status` (every 2 minutes, honours `Retry-After`); the `rate_limits` Codex records in its rollouts when the account cannot be asked |
| Stats, history | `~/.claude/projects/**/*.jsonl` | `~/.codex/sessions/**/rollout-*.jsonl`, names from `session_index.jsonl` |
| Cost | API-equivalent estimate | not shown (tokens only) |
| Health | `.credentials.json` expiry dates, `mcp-needs-auth-cache.json` | `auth.json` mode and token expiry claim |
| Account | `~/.claude.json` `oauthAccount`: name, email, organization, role | id token claims: name, email, organization, plan |
| Setup | plugins, `~/.claude/skills`, MCP servers | `config.toml` plugins and MCP servers, `~/.codex/skills` |
| Status page | status.claude.com | status.openai.com |
| Resume | `claude --resume <id>` | `codex resume <id>` |

`CLAUDE_CONFIG_DIR` and `CODEX_HOME` are honoured. The helper never writes the
agents' files and never refreshes or prints a token: it reads only expiry
dates and the plan name. It writes only `~/.cache/agent-pulse/` (scan caches,
usage readings for the forecast, rendered tones) and the shell writes
`~/.local/state/agent-pulse/` (pins, alert log) and the settings file.

Codex does not record approval prompts in its rollouts, so a Codex session is
either working or waiting; "needs approval" alerts are Claude-only. Codex
limits are shared with ChatGPT, so they are read from the account; the local
record (used only when the account cannot be asked) misses ChatGPT use and
anything since Codex last ran on this computer, and the panel marks it.

Window jumping is X11: the helper walks the session's process ancestry and
activates the first window that `xdotool search --pid` finds. Sessions in tmux
or over SSH cannot be found. Terminals open through `dwm-terminal`.

## Settings

`~/.config/dwm-titus/agent-pulse.json`, created as `{}`; missing keys keep
their defaults. Edit the file or use `call agentpulse setting <key> <value>`.
The Setup tab writes the sound keys.

| Key | Default | Meaning |
|---|---|---|
| `colorScheme` | `agent` | `agent`: each agent's palette (Claude coral, Codex green); `theme`: the desktop theme |
| `barStyle` | `single` | `single`: one pill with the Codex mark, the highest limit and every waiting session; `split`: one pill per agent |
| `claudeTab`, `codexTab` | `true` | Show the agent's tab (and its pill with `split`) |
| `barWindow` | `session` | Limit on the bar: `session` or `weekly` |
| `showRemaining` | `true` | Show limits as what is left (`18% left`); `false` shows what is used |
| `showPercent` | `true` | Percentage next to the mark |
| `showWaitingCount` | `true` | Badge with sessions waiting |
| `pulse` | `true` | Shake the mark when a session finishes or needs you |
| `colorBar` | `true` | Colour the mark by usage |
| `contextual` | `false` | Hide the pills while no session runs |
| `pollMs` | `1500` | Session check interval (750-10000) |
| `usageIntervalSec` | `300` | Claude usage fetch interval (300-3600) |
| `alertWaiting` | `true` | Cards when a session finishes or needs you |
| `waitingDelaySec` | `10` | Wait before "Waiting for you" |
| `finishedAfterSec` | `120` | A run this long counts as finished |
| `alertLimits` | `true` | Alerts at 75% / 90% and on reset |
| `alertContext`, `contextWarnPct` | `true`, `80` | Context-window alert and threshold |
| `alertJobs` | `true` | Claude background job alerts |
| `statusCheck` | `true` | Check the status pages |
| `costEstimates` | `true` | Claude cost estimates |
| `sounds`, `soundVolume` | `true`, `70` | Tones and volume |
| `soundFinished`, `soundNeedsYou`, `soundWarning` | `pulse` | `pulse`, `pulse-marimba`, `pulse-glass`, a freedesktop sound name, a file path, or `none` |
| `editor` | `auto` | "Open in editor": `auto` (`$VISUAL`/`$EDITOR` in a terminal), `code`, `zed`, `nvim` |

## IPC

```sh
quickshell ipc --path "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml" call agentpulse <function>
```

`toggle`, `open`, `close`, `openTab <claude|codex|live|usage|stats|history|setup|codex:usage>`,
`refresh`, `focusWaiting`, `cycleWaiting`, `isOpen`, `waitingCount`,
`launch <claude|codex>`, `dismissCards`, `sounds <finished|needs|warning>`,
`alerts`, `clearAlerts`, `testAlert <kind>`, `testSound <kind>`,
`setting <key> <value>`, `status`.

`config/hotkeys.toml` carries two commented bindings (Super+Alt+C to toggle,
Super+Alt+J for the next waiting session).

## Differences from Claude Pulse

- Two agents, each with its own tab, pill, palette and data.
- X11 window activation through `xdotool` instead of Hyprland dispatch; the
  dwm panel, popups and `dwm-terminal` instead of Omarchy's.
- Settings in a JSON file instead of Omarchy's `shell.json`.
- The tones are rendered by the helper on first use instead of shipped WAVs.
- Codex: limits from the account's `/status` endpoint, no costs, no approval
  detection, no background jobs or subagent breakdown.

## Validation

```sh
scripts/run-tests make check-agent-pulse      # helper unit tests, model tests (when node exists), X11 runtime
node tests/test-agent-pulse-model.js
```

`tests/test-agent-pulse-xvfb.py` runs a private Quickshell under dwm on Xvfb
with screenshot-mode data (`~/.cache/agent-pulse/<agent>/demo.json`).
