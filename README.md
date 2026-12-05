# vibe-acp-godot

A self-contained **Godot addon** that chats with [Mistral Vibe](https://mistral.ai)
over the **Agent Client Protocol (ACP)**: it spawns `vibe-acp` and speaks
newline-delimited JSON-RPC 2.0 with it over the process's stdio pipe — no
bridge process or network socket needed.

Two ways to use it:

- **Godot editor addon** — a bottom-panel dock ("Vibe" tab) inside the editor.
- **Standalone app panel** — embed `VibeAcpDock` (a plain `VBoxContainer`) in
  your own runtime UI, e.g. a modelling tool.

See `addons/vibe_acp/README.md` for full usage, architecture and settings docs.

## Linking into a project

Godot discovers editor plugins under `res://addons/`, so the addon must appear
there. Recommended on a single Unix machine: a **symlink** from the project to
this repo, so edits here are instantly live in every linked project:

```bash
mkdir -p your-project/addons
ln -s "$PWD/addons/vibe_acp" your-project/addons/vibe_acp   # or a relative symlink
```

Then enable **Vibe ACP** in Project → Editor Settings → Plugins. On Windows (or
for sharing via git alone), copy or `git submodule add` `addons/vibe_acp/`
instead of symlinking.

## Layout

```
addons/vibe_acp/            # the addon (code + plugin.cfg + README)
└── tests/                  # GdUnit4 suites for the addon
```

## Running the addon's tests

The suites need GdUnit4 in the host project. From any linked project that has
it (e.g. pandei):

```bash
godot --headless --path . --import
godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://addons/vibe_acp/tests/ --ignoreHeadlessMode
```

## Requirements & limitations

- Desktop platform only (spawning `vibe-acp` over stdio; no web exports).
- The `vibe-acp` executable (`uv tool install mistral-vibe`), auto-detected from
  `~/.local/bin` and `PATH`; sign in once via `vibe --setup` (the addon does not
  implement browser auth).
