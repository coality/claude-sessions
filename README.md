# claude-sessions

One tmux session, one window per project, one [Claude Code](https://claude.com/claude-code)
instance in each — started, listed, stopped and reloaded with a single command.

Contexts stay separate because Claude Code keys its history on the working directory:
one directory per project means one conversation, one memory, one `CLAUDE.md` per project.
Each instance is started with `--rc`, so every project also shows up on
[claude.ai/code](https://claude.ai/code) and can be resumed from the web or a phone —
published under its project name, not the `ovael-1e` style name Claude derives from the
directory (`ls` flags any mismatch, `rename` fixes a running park in place).

## Install

```sh
git clone https://github.com/<you>/claude-sessions.git
ln -s "$PWD/claude-sessions/claude-sessions" ~/.local/bin/claude-sessions
claude-sessions config --init
claude-sessions add-project api ~/code/api
claude-sessions init
```

Requirements: `tmux`, `python3`, and the `claude` CLI.

## Commands

| Command | Aliases | What it does |
|---|---|---|
| `init` | | Create the tmux session and start one Claude instance per project. Each project resumes with `--continue` when it already has history, and trust is pre-granted before launch. Attaches at the end unless `-d`. |
| `ls` | `list` | Per-window state — `active`, `BLOQUÉE (confiance)`, `arrêtée (shell)` — plus each instance's Remote Control URL. With no session running, lists the configured projects and whether each is ready. Warns when a published name drifts from its window name. |
| `attach` | | Attach to the session — `switch-client` when you are already inside tmux. |
| `stop` | | Ctrl-C, then `/exit`, then SIGTERM if needed, waiting up to `graceTimeout`; kills the session once every instance is out. |
| `reload` | | `stop` then `init`. Every project picks up where it left off. |
| `rename` | | Realign each running instance's published name with its window name, in place — no restart, no lost work. |
| `trust` | | Answer any pending *"Is this a project you trust?"* dialog on a running park. |
| `add-project <name> <dir>` | `add` | Add a project to the config, pre-grant its trust flag, and open its window right away if the park is running — no reload needed. |
| `remove-project <name>` | `rm-project`, `remove` | Stop that instance, close its window, drop it from the config. Directory, history and trust flag are kept. |
| `config` | | Print the effective configuration. `--init` writes a starter file instead. |
| `doc` | | Full documentation: model, files touched, known pitfalls. |
| `help` | `-h`, `--help` | Usage summary. |

Run with **no command** to attach if the session exists, otherwise `init`.

## Options

| Option | Applies to | Effect |
|---|---|---|
| `-d`, `--detach` | `init`, `reload`, no-command | Do not attach at the end — leave the park running in the background. |
| `-f`, `--fresh` | `init`, `reload` | Ignore existing history: launch without `--continue`, so every project starts a brand-new conversation. |
| `--now` | `stop`, `reload` | Skip the graceful stop and kill the session immediately. Faster, but an instance may lose the tail of its history. |
| `--no-trust` | `init`, `reload`, `add-project` | Do not pre-grant or auto-answer the trust dialog. You get an explicit warning instead of a silently frozen window. |
| `--init` | `config` | Create a starter configuration file. |

Running `stop` or `reload` **from inside the target session** would kill the shell issuing the
command, so the script re-execs itself detached and logs to `/tmp/<session>-<command>.log`.

## Configuration

`~/.config/claude-sessions/config.json` — or `$XDG_CONFIG_HOME/claude-sessions/config.json`,
overridden by `CLAUDE_SESSIONS_CONFIG`.

```json
{
  "session": "claude",
  "claudeBin": "claude",
  "claudeArgs": ["--permission-mode", "auto"],
  "remoteControl": true,
  "graceTimeout": 20,
  "autoTrust": true,
  "claudeConfigDir": "~/.claude",
  "claudeJson": "~/.claude.json",
  "projects": [
    { "name": "api", "dir": "~/code/api" },
    { "name": "infra", "dir": "/opt/infra" },
    "~/code/website"
  ]
}
```

| Key | Type | Default | Meaning |
|---|---|---|---|
| `session` | string | `"claude"` | tmux session name. |
| `claudeBin` | string | `"claude"` | Binary to run — a name on `PATH` or an absolute path. |
| `claudeArgs` | array or string | `["--permission-mode", "auto"]` | Flags passed to every instance. A string is split shell-style. |
| `remoteControl` | bool | `true` | Add `--rc <name>` and publish each session on claude.ai/code. |
| `graceTimeout` | int | `20` | Seconds `stop` waits for instances to quit before forcing. |
| `autoTrust` | bool | `true` | Pre-grant the trust flag for configured directories, and answer any residual dialog. |
| `claudeConfigDir` | path | `"~/.claude"` | Where Claude keeps `projects/` (history) and `sessions/` (published names, Remote Control ids). |
| `claudeJson` | path | `"~/.claude.json"` | File holding the per-directory `hasTrustDialogAccepted` flags. |
| `projects` | array | `[]` | Window order = list order. Each entry is `{ "name", "dir" }`, or a bare string whose basename becomes the name. |

Invalid entries are skipped with a message on stderr: missing `name`/`dir`, a name containing
a space, tab or `|`, or a duplicate name or directory. `add-project` / `remove-project` rewrite
this file (keeping a `.bak`, atomic replace), so hand-editing is optional — but any comments
in the file would be lost.

### Naming

Each window launches with `CLAUDE_CODE_SESSION_NAME=<project>`, which is what makes the
session appear under its project name everywhere: claude.ai/code, `/agents`, peer listings.
Passing `--rc <name>` alone is **not** enough — the value never reaches session registration
(verified on Claude Code 2.1.226), and Claude falls back to the directory basename plus two
random hex characters. On a park that is already running, `rename` fixes this in place.

## Environment variables

They override the configuration file — handy for one-off runs and for testing.

| Variable | Overrides | Default |
|---|---|---|
| `CLAUDE_SESSIONS_CONFIG` | path to the config file | `$XDG_CONFIG_HOME/claude-sessions/config.json` |
| `CLAUDE_TMUX_SESSION` | `session` | `claude` |
| `CLAUDE_BIN` | `claudeBin` | `claude` |
| `CLAUDE_CONFIG_DIR` | `claudeConfigDir` | `~/.claude` |
| `CLAUDE_JSON` | `claudeJson` | `~/.claude.json` |
| `CLAUDE_GRACE_TIMEOUT` | `graceTimeout` | `20` |
| `CLAUDE_AUTO_TRUST` | `autoTrust` (`1`/`0`) | `1` |
| `CLAUDE_SETTLE_SECONDS` | how long `init` watches for a residual trust dialog | `10` |

## Examples

```sh
# Start the whole park and stay in the terminal you were in
claude-sessions init -d

# What is running, and where can I reach it from my phone?
claude-sessions ls

# Add a project mid-flight — its window opens immediately, nothing else restarts
claude-sessions add-project laptop-ph ~/laptop-ph

# Names drifted (park started before this feature): realign without interrupting anyone
claude-sessions rename

# Pick up every project after a reboot, then jump in
claude-sessions

# Start over: same projects, fresh conversations, no --continue
claude-sessions reload -f

# Emergency: drop everything now, do not wait for instances to flush their history
claude-sessions stop --now

# One-off park with a different session name and only one project
CLAUDE_SESSIONS_CONFIG=~/solo.json CLAUDE_TMUX_SESSION=solo claude-sessions init -d

# Dry-run the whole thing against a fake claude binary — the real park is untouched
CLAUDE_SESSIONS_CONFIG=/tmp/test.json CLAUDE_TMUX_SESSION=claudetest \
CLAUDE_JSON=/tmp/claude.json.copy CLAUDE_BIN=/tmp/fake-claude \
claude-sessions init -d
```

Inside the session: `Ctrl-b <n>` jumps to window *n*, `Ctrl-b w` lists them, `Ctrl-b d`
detaches and leaves every instance running.

## The trust dialog

Since Claude Code 2.1, opening an unknown directory prompts *"Is this a project you trust?"*
and the instance **waits there**: nothing starts, no session is published, and the project is
simply missing from claude.ai/code — with no error anywhere.

`init` handles it: it writes `hasTrustDialogAccepted` in `~/.claude.json` for the configured
directories **only**, while the park is down (a live instance would rewrite that file over it),
then answers any dialog that still shows up. Opt out with `--no-trust` or `"autoTrust": false`,
and you get a clear warning instead of a silent freeze.

## Tests

```sh
./tests/run.sh
```

34 end-to-end tests against a throwaway tmux session, a temporary config and a fake `claude`
binary. Your real session, config and history are never touched.

## License

MIT
