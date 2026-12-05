# Vibe ACP (Godot editor plugin)

Chat with [Mistral Vibe](https://mistral.ai) from a bottom-panel dock inside the
Godot editor, via the **Agent Client Protocol (ACP)**: the plugin spawns
`vibe-acp` and speaks newline-delimited JSON-RPC 2.0 with it over the process's
stdio pipe. No bridge process or network socket is needed — Godot 4's
`OS.execute_with_pipe()` returns a non-blocking bidirectional `FileAccess`,
which the plugin polls from `_process`.

This README is the canonical doc for the tool. The addon is **self-contained**:
all code lives in this directory (`addons/vibe_acp/`), so the whole folder can
be copied into any Godot project's `addons/` and enabled there.

## Reusing outside the editor (standalone app panel)

The protocol core (`acp_*.gd`, `pipe_transport.gd`, `git_branch.gd`,
`markdown_*.gd`, `transcript_roles.gd`, `permission_text.gd`) is UI-free
`RefCounted` and works unchanged at runtime. To embed the chat UI in a
standalone app (not an editor plugin):

1. Copy `addons/vibe_acp/` into the app and instantiate `VibeAcpDock` as a
   panel (it is a plain `VBoxContainer`, not `@tool`).
2. Set `dock.open_file_handler = Callable(resolved_path, line)` to handle
   `res://path:line` transcript links (default: editor script/scene editors,
   editor-only; without a handler the click is a no-op at runtime).
3. Optionally set `dock.client_info` to identify the app to the agent.
4. Set `VibeAcpSettings.runtime_persistence = true` at startup so settings
   persist to `user://vibe_acp_settings.json` (EditorSettings only exists in
   the editor; without this, settings are volatile at runtime).

Note: spawning `vibe-acp` needs a desktop platform — no ACP over stdio in web
exports.

## Enable

Link this repo's `addons/vibe_acp/` into your project (see the repo README),
then enable Project → Editor Settings → Plugins → **Vibe ACP**. The dock
appears in the bottom panel under the **Vibe** tab. It auto-connects on editor
start (`vibe_acp/auto_connect`).

The plugin needs the `vibe-acp` executable (installed with
`uv tool install mistral-vibe`). It is auto-detected from `~/.local/bin` and
`PATH`; override with the `vibe_acp/executable` editor setting. Sign in via the
CLI once (`vibe --setup`) if you haven't — the plugin does not implement
browser auth.

## Using the dock

- **Toolbar** — icon buttons (bundled SVGs in `icons/`, so they render in the
  editor and in standalone apps alike; the editor's native icons are preferred
  when available): ✕ disconnects and kills the agent process (Connect is hidden
  while connected), ＋ starts a fresh session and clears the transcript, ⤓
  sends `/compact`, ⟳ re-queries the session list. All have tooltips. The header
  is an `HFlowContainer`, so at narrow widths the controls wrap to more rows.
- **Session dropdown** — populated automatically (`session/list`); pick one to
  resume it (`session/load`). The selection always mirrors the current session:
  it shows the current session's entry when that session appears in the list,
  and shows the **Session** placeholder while the current session is not listed
  yet (a fresh session is not persisted by vibe-acp until its first prompt —
  right after editor start or the ＋ button).
- **Startup session** — on editor start the dock opens a **new** session by
  default (no auto-resume), so quitting the editor mid-turn can never make the
  agent silently pick up an abandoned task on the next start. Resume a previous
  session manually via the Session dropdown. Set `vibe_acp/auto_resume=true` to
  auto-resume the last session instead — but even then, a session that was
  still working when the editor closed (`vibe_acp/last_session_busy`) is
  skipped and only resumable manually.
- **Mode dropdown** — approval mode (`session/set_mode`: ask / accept-edits /
  smart-approve / auto-approve), persisted in `vibe_acp/approval_mode`. The
  current mode is self-explanatory, so there is no extra "Mode" label.
- **Compact (⤓)** — sends `/compact` so the agent summarizes its context; useful
  before a long task or when the status bar's token usage gets high.
- **Status bar** — a slim row *beneath* the prompt input (smaller font, on a
  translucent dark background strip so it reads as its own section below the
  input, distinct from the editor's bottom panel/tab bar) holds all passive
  status text, keeping the header for interactive controls only. Sections are
  separated by vertical bars: the current **git branch** of the project
  (`git: <branch>`, `HEAD@<sha>` when detached, hidden when the project is not
  a git checkout; refreshed every second, so switching branches in a terminal
  shows up live) as a dropdown — pick another local branch to `git checkout`
  it, or the trailing **New…** entry to create and switch to a new branch via
  a name dialog (OK/Cancel), the connection/session state, the active **model**
  (the `model` session config option from `configOptions`, refreshed by
  `config_option_update`), the turn state
  (`working…` / `stopping…` / `idle`) and the token usage (`used/size tok`,
  plus the plan and monthly allowance from the `account/read` extension —
  e.g. `· Pro · usage █      15% · PAYG`, the same block bar the vibe CLI
  footer shows; the budget part is absent when the active model/plan has
  no billing data).
  `account/read` hits the billing API, so it is sent once when a session
  becomes ready and afterwards at most once a minute, and only when a
  `usage_update` showed real token use in that window — an idle session
  never triggers a call. Sections without
  text are hidden and exactly one bar separates consecutive visible sections.
- **Transcript** — roles are visually distinct: `You:` (blue), `Vibe:`,
  `tool:` (yellow), `[sys]`/`[err]`. Sent prompts render their `You:` line
  **locally on send**: vibe-acp ≥ 3.2.0 only echoes `user_message_chunk` back to
  the Mistral VS Code client, so for every other client the dock draws the line
  itself (an agent echo, if any, is deduped). `Vibe:` messages render a small markdown
  subset (bbcode stays off): pipe tables become real tables (bold header,
  content-proportional column widths, cell padding and visible cell borders via
  the transcript's `table_border` theme override), `` `code` `` and fenced code blocks render
  monospace in the code color, `**bold**`/`*italic*` are styled, `#`-headers
  render bold at a scaled font size, list items get `•` bullets (ordered markers
  kept), and `---` draws a rule line. Fence contents are never
  table/emphasis-parsed. Streaming holds back partial lines that could still
  gain markup and not-yet-confirmed tables, so the transcript stays append-only
  and plain prose still streams live. This can be switched off with
  `vibe_acp/render_markdown=false` (Project Settings dialog) for raw text.
  `You:`, tool and sys lines stay literal. Tool lines with
  file locations render clickable `res://path:line` links that open the file in
  the editor. Long lines wrap. A whole **blank line is inserted whenever the
  visual "mode" changes** — `You:` / `Vibe:` / `Thought` / a run of tool lines /
  `[sys]`-style log lines — while consecutive items of the same mode (several
  tool lines together, several `Thought` links) stay grouped without gaps, and
  multiline items keep their internal lines tight. **Thoughts are not inline**: thought text is
  buffered, never appended to the chat (so long reasoning never pushes the rest
  of the conversation up). While the agent thinks, a clickable gray `Thinking`
  link (animated dots) sits at the bottom of the chat area; when the block
  finishes it becomes a static `Thought` link line in the transcript. The
  transcript is strictly append-only. Clicking either link opens the thought
  dialog. (Note: `session/load` in current vibe-acp replays the full history as
  `session/update`s, so a resumed session's past turns — including their
  `Thought` links — are rendered too.)
- **Thought dialog** — click `Thinking`/`Thought` to read the whole thought block
  in a read-only, selectable dialog that opens scrolled to the end (and follows
  the end while the block still streams, if you're already at the bottom). While
  streaming, the dialog live-updates as more thinking arrives. Thought text renders
  the same markdown subset as `Vibe:` messages (unless `vibe_acp/render_markdown=false`).
- **Input** — long prompts wrap inside the multi-line box. Ctrl/Cmd+Enter
  sends. The **Send** button is enabled exactly
  when Ctrl+Enter would work (both use the same `_can_send()` check: connected,
  a session is ready, and no turn is running). **Stop** sends
  `session/cancel` (a notification per the ACP spec — no response is expected
  or awaited) and is only enabled while a turn is actually running. Because
  the cancel is asynchronous — the turn ends when `prompt_finished` arrives —
  the button switches to a busy **Stopping…** state after being pressed, so it
  can't be spammed while a previous stop is still in flight.
- Tool-call approvals pop a dialog (`session/request_permission`); file writes
  via `fs/write_text_file` pop a confirmation. Both are cancelled automatically
  if the agent disconnects.

## Architecture

```
addons/vibe_acp/
├── plugin.cfg                  # registers the plugin (script="plugin.gd", relative to the cfg)
├── plugin.gd                   # EditorPlugin: adds/removes the dock
├── vibe_dock.gd                # the dock: header controls (icon buttons Connect/Disconnect, New, Compact, refresh + Session and Mode dropdowns), transcript, input row, and the slim status bar (git branch dropdown, connection/session, turn state, token usage, separated by bars)
├── ui_icons.gd                 # icon loading: editor theme icon when available, bundled SVG fallback (works in standalone apps)
├── icons/                      # bundled SVG icons (close, plus, compact, reload, chevrons) used by the toolbar and dialogs
├── permission_dialog.gd / permission_text.gd   # permission-request dialog
├── thought_dialog.gd           # read-only "thinking"/"thought" viewer behind the transcript link
├── new_branch_dialog.gd        # "New branch" name dialog (OK/Cancel) behind the branch dropdown's New… entry
├── acp_client.gd               # high-level ACP ops: initialize/new/load/list/prompt/cancel/set_mode
├── acp_dispatcher.gd           # routes responses / notifications / server→client requests
├── acp_connection.gd           # poll()-based message pump, request ids
├── acp_codec.gd                # newline-delimited JSON-RPC framing (AcpCodec.LineBuffer)
├── acp_transport.gd / pipe_transport.gd  # transport iface + stdio pipe transport abstraction
├── acp_fs_handler.gd           # fs/read_text_file / fs/write_text_file, confined to the project root
├── git_branch.gd               # current-branch read, local-branch listing, branch switching and branch creation for the status-bar dropdown (pure .git file reads, except switch_branch()/create_branch(), which run git checkout behind an injectable runner)
├── transcript_roles.gd         # transcript role colors and prefixes (update-kind → role/prefix mapping, UI-free)
├── markdown_blocks.gd          # UI-free parser for the agent-message markdown subset (pipe tables, `code`, **bold**, *italic*; fences kept raw) + push_*/pop() emitter for the bbcode-off transcript
├── markdown_stream.gd          # streaming front-end: holds back partial lines and unresolved tables so the append-only transcript never needs rewriting
└── vibe_acp_settings.gd        # editor settings (executable, approval mode, stored session, auto-connect/auto-resume flags)
tests/                          # GdUnit4 suites (vibe_dock_*_test.gd, git_branch_test.gd, acp_*_test.gd, …)
```

Data flow: `vibe_dock._process` → `AcpClient.pump()` → `AcpConnection.poll()`
→ `AcpDispatcher.handle_message()` → signals → dock renders.

## Editor settings keys

| Key | Default | Meaning |
|---|---|---|
| `vibe_acp/executable` | auto-detect | path to the `vibe-acp` binary |
| `vibe_acp/auto_connect` | `true` | connect on editor start |
| `vibe_acp/auto_resume` | `false` | auto-resume the last session on editor start (interrupted sessions are never auto-resumed) |
| `vibe_acp/last_session_id` | — | last active session (written only after your first prompt) |
| `vibe_acp/last_session_busy` | `false` | internal: last session was mid-turn when the editor/agent went away |
| `vibe_acp/approval_mode` | — | approval mode applied on session start |
| `vibe_acp/render_markdown` | `true` | render the markdown subset in `Vibe:` messages and the thought dialog (set `false` in this settings dialog for raw text; applies to newly streamed text) |

## Tests / verification

```bash
godot --headless --path . --import
godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests/ --ignoreHeadlessMode
```

## TODO

- **Editor crash when dragging the permission dialog** (2026-11-23): moving the
  "Vibe requests permission" dialog (`permission_dialog.gd`,
  `session/request_permission`) by its titlebar crashed the whole editor to
  desktop with **signal 11 (SIGSEGV)**. Details live in `~/.xsession-errors` —
  the file's only `handle_crash` entry: `Program crashed with signal 11`, engine
  `v4.7.2.stable.official (ed1daf0bf001b61586d9930840f2f1394092c079)`, binary
  `~/.local/share/godot/4.7.2/godot`, load address `0x400000`, 15-frame C++
  backtrace but **unsymbolized** (official stripped binary; top frames
  `main+0x229df84`, `main+0x17b68a0`, `main+0x1388d0c`, `main+0x1734ae4`,
  `main+0x1739b00`, `main+0x3e0be80`, … `main+0x11d08`, then libc startup). The
  editor's own log files (`~/.local/share/godot/app_userdata/pandei/logs/`) only
  contain headless runs (latest is the GdUnit4 suite, exit code 0), so the crash
  left no log there; no coredump either (`coredumpctl` not installed,
  `/var/lib/systemd/coredump/` empty, no journal entries). Next step: reproduce
  with a debug/self-compiled build and symbolize the offsets with `addr2line` to
  get real frames; until fixed, don't drag the dialog — answer it in place.
## Known limitations

- **Resume replays history**: current vibe-acp (≥ 3.2.x) replays the full
  session history as `session/update`s on `session/load`, so a resumed session
  shows its past turns — including past `You:` lines. Live prompts are not
  echoed by the agent (see Transcript above), so those render locally instead.
  Full history also lives in `~/.vibe/logs/session/…` (view with `vibe --resume`).
- **Interrupted sessions are not auto-resumed**: if the editor is quit (or the
  agent process dies) while a prompt is in flight, `vibe_acp/last_session_busy`
  stays set and the next start opens a fresh session instead. The interrupted
  session remains in the Session dropdown for a manual resume.
- **Sessions with zero input are not persisted** by vibe-acp; that's why
  `last_session_id` is only stored after the first prompt is sent.
- `terminal/*` requests are declined — the agent uses its own shell tools.
- Emoji in agent messages need a system emoji font (e.g.
  `sudo apt install fonts-noto-color-emoji`) and an editor restart.
- `plugin.cfg`'s `script=` must be a path **relative** to the cfg file — keep
  the addon self-contained under `addons/vibe_acp/` so it can be copied into
  other projects as-is.
