# Rex configuration

The configuration is organized by responsibility under `mods/`. The root
[`init.lua`](init.lua) loads the pane, prompt, and Git modules in that order.

| Module | Contents | Guide |
| --- | --- | --- |
| `mods/pane.lua` | Ctrl+A followed by c creates a new tab; h/j/k/l focuses left/down/up/right without wrapping; s splits horizontally with a new pane below; v splits vertically with a new pane on the right; b breaks the focused pane into its own window (tab) in the same session. | |
| `mods/prompt/` | Shell word movement and the previous-argument picker. | [Prompt controls and setup](mods/prompt/README.md) |
| `mods/process-directory.lua`, `mods/agent-cwd.rb` | Shared directory lookup: active Codex or Claude session directory when available, otherwise foreground process cwd. | |
| `mods/git/` | Shared Git tool toggle: Ctrl+Cmd+D for `revdiff --untracked`, Ctrl+Cmd+G for `lazygit`. | |

For Codex and Claude, splits and the Git actions read root session logs held
open by that pane’s process. Codex uses the latest turn directory; Claude uses
the latest root record's cwd matching the transcript's session ID. Delegated
agent records are excluded. Missing, ambiguous, or unavailable session metadata
falls back to process cwd. It uses macOS’s Ruby and `lsof`.
Run `ruby mods/git/verify-codex-cwd.rb` to verify resolution with real open logs.

When a review finishes, its annotations are printed and copied to the macOS
clipboard. Empty reviews and failed commands leave the clipboard unchanged.
The helper also preserves revdiff's optional exit code 10 for annotations.

Ctrl+Cmd+D opens revdiff; Ctrl+Cmd+G opens lazygit. Both open a pane on the
right and focus it for keyboard input. Press the same shortcut again from any pane in
that tab to close that tool’s panes. Other tabs are
independent. The toggle reads the live layout, so manual closes and config
reloads need no separate state reset. The `revdiff` and `lazygit` terminal
labels identify their panes; each tool toggles independently. The shared
`terminal-toggle.lua` component handles layout, directory lookup, Git validation,
opening, and closing. Outside a Git working tree, Rex reports a warning and
leaves the layout unchanged. Nested folders and linked worktrees are supported.
Run `ruby mods/git/verify-git-toggle.rb revdiff` and
`ruby mods/git/verify-git-toggle.rb lazygit` to verify against the running server
with the real tools in disposable sessions. The reports and rendered terminal
captures are `/tmp/rex-{revdiff,lazygit}-toggle-verification.md` and
`/tmp/rex-{revdiff,lazygit}-toggle-screen.txt`.
These suites resolve the binding and invoke its server action. After changing
shortcut modules, also select a disposable Git repository in the Rex app and
press each actual shortcut twice to verify opening and closing. This checks
that the app refreshed its cached keymap after reload.

After changing the configuration, use Rex's config check and reload commands.
The pane and Git modules use `require` so Rex includes them in the configuration
hash and clients refresh their shortcuts when they change. Using `dofile` for
shortcut modules can leave the app's cached keymap unchanged after a reload.
See the Rex [configuration documentation](https://www.superlogical.com/rex/docs/customize/config).

The s/v splits query the existing pane's foreground process at keypress time,
resolve its agent worktree or process directory, and open the new shell there.
They report an error if no directory can be read. A shell's last reported
directory does not override the live lookup.

Run `ruby mods/verify-pane-cwd.rb` against the running Rex server after reloading
the config. It sends both shortcuts in disposable sessions for shells, ordinary
commands, and agent fixtures that hold session logs open with a different
worktree directory. Fixtures include delegated records, incomplete log writes,
stale reported directories, spaces, and quotes. It checks directory, split
orientation, anchor, and focus, then removes its sessions. The agent fixtures
use Homebrew's `gsleep`. Optional `SESSION SOURCE_BLOCK EXPECTED_DIRECTORY`
arguments also verify an existing agent pane, closing test splits and restoring
focus afterward. Claude session parsing is covered by fixtures; no live Claude
CLI was available during verification.
The readable verification report is `/tmp/rex-split-cwd-verification.md`.
