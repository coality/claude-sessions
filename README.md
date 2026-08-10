# claude-sessions

One tmux session, one window per project, one [Claude Code](https://claude.com/claude-code)
instance in each — started, listed, stopped and reloaded with a single command.

Contexts stay separate because Claude Code keys its history on the working directory:
one directory per project means one conversation, one memory, one `CLAUDE.md` per project.
Each instance is started with `--rc`, so every project also shows up on
[claude.ai/code](https://claude.ai/code) and can be resumed from the web or a phone.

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

| Command | What it does |
|---|---|
| `init` | Create the tmux session and start one Claude instance per project (resumes each project with `--continue`) |
| `ls` | Per-window state: running, blocked, stopped — plus its Remote Control URL |
| `attach` | Attach to the session |
| `stop` | Stop every instance cleanly, then kill the session |
| `reload` | `stop` then `init`; every project picks up where it left off |
| `add-project <name> <dir>` | Add a project and open its window right away — no reload |
| `remove-project <name>` | Stop that instance, close its window, drop it from the config |
| `trust` | Answer any pending "Is this a project you trust?" dialog |
| `config [--init]` | Show the configuration, or create a starter one |
| `doc` | Full documentation: model, files touched, known pitfalls |

Options: `-d/--detach`, `-f/--fresh` (ignore history), `--now` (skip the graceful stop),
`--no-trust`. Run with no command to attach if the session exists, otherwise `init`.

## Configuration

`~/.config/claude-sessions/config.json` (override with `CLAUDE_SESSIONS_CONFIG`):

```json
{
  "session": "claude",
  "claudeBin": "claude",
  "claudeArgs": ["--permission-mode", "auto"],
  "remoteControl": true,
  "graceTimeout": 20,
  "autoTrust": true,
  "projects": [
    { "name": "api", "dir": "~/code/api" },
    "~/code/infra"
  ]
}
```

Project order is window order. A bare string is shorthand — the name becomes the directory's
basename. `add-project` / `remove-project` rewrite this file (with a `.bak`), so hand-editing
is optional.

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

33 end-to-end tests against a throwaway tmux session, a temporary config and a fake `claude`
binary. Your real session, config and history are never touched.

## License

MIT
