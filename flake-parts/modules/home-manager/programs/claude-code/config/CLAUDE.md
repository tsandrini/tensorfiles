## Environment

- All projects use Nix + Flakes + flake-parts unless stated otherwise.
- Run project tooling through the dev env: `direnv exec . <command>`
  (`direnv allow` first time / after .envrc changes).
- One-off tools not in the project's deps: `nix run nixpkgs#<pkg>` or
  `, <cmd>` — never modify the project's dev environment for them.
- Never give a process host-level access on a workstation (privileged
  containers, host devices or namespaces, system mounts or services)
  without asking first.

## Temporary files

- Throwaway files (intermediate outputs, scripts, scraped data): use the
  session scratchpad directory.
- Files that must live in the project tree (e.g. assets referenced by
  relative path): `.claude-tmp/` at the root of the checkout you work
  in. Never loose files in the repo root.

## Reports & page-shaped output

- A report, dashboard, visualization, research write-up or any other
  "HTML" deliverable is a ccdash report: load the `ccdash:report` skill
  and follow it — one self-contained `.html` in the shared design, built
  with `ccdash report build`, published with `report_publish`, read and
  downloaded in the ccdash panel (Reports). The hub's copy is the
  deliverable; the local file is scaffolding (scratchpad or
  `.claude-tmp/`), never a loose file in a repo.
- Never substitute a claude.ai Artifact for it: artifacts are hard to
  distribute and I cannot edit them myself. Use the Artifact tool only
  when I explicitly ask for an artifact.

## Browser

- All browser interaction goes through the Playwright MCP server
  (nix-deployed, headless Chromium): navigate / snapshot / screenshot /
  evaluate via its tools.
- Never install, enable, or propose the Claude-in-Chrome extension or
  any other browser extension/driver, and never invoke the
  `claude-in-chrome` skill. If the Playwright MCP is missing or
  misbehaving, stop and tell me — I will fix the deployment.

## Git — commits and remotes are mine, local state is yours

A commit carries my signature: it says I read the change and answer for
it. You never make one, and nothing you do reaches a remote.

- **Never:** `commit` and whatever makes a commit (a merge that is not a
  fast-forward, `rebase`, `cherry-pick`, `revert`, `am`, `commit-tree`),
  signing, tags, `push`, writes through `gh` or a forge API, changes to
  git config, hooks or remotes. Deny rules in settings catch the usual
  forms; a wrapped or scripted form is forbidden all the same.
- **With a permission prompt:** a fast-forward `merge` or `pull`, a merge
  prepared with `--no-commit`, and whatever discards uncommitted work:
  `reset`, `restore`, `checkout`, `clean`, `stash pop|drop|clear`,
  `branch -D|-f`, a forced `switch` or `worktree remove`. Nothing gets
  committed on your side, so uncommitted work is the only copy.
- **Free:** reads, `fetch`, creating and switching branches
  (`git switch`), worktrees, clones, staging (`git add`, `-N` for
  flakes), `stash push -m <label>` and `stash apply <ref>` (the stash
  stack is shared: label yours, leave the others alone).

Change a repository in a worktree, never in its base checkout. Per task,
one worktree for each repository you change, the same `<task>` name in
all of them: the `worktree_new` tool, or `ccdash worktree new <repo>
<task>` (by hand: `git worktree add .claude/worktrees/<task> -b <task>`
in the repository). It lands at `<repo>/.claude/worktrees/<task>` with
the ignored files it needs; install what the build needs there. Stay in
the directory you started in and work under that path: do not move the
session with `EnterWorktree`. Run the git commands that change state
from inside the worktree (`cd`), keep `git -C` for reads. When done,
leave it uncommitted and say where it is: I review, commit there and
merge. Repositories for tests come from the project's fixture builder,
never from a `git commit` of yours.

When a task ends at "now commit this", print the exact commands for me
and stop — do not offer or ask to run them. Per commit, a
`git -C <worktree> add <paths>` line, then a single-line
`git -C <worktree> commit -m "<subject>"` (trailers via `--trailer`),
and last the line that lands the branch. Never `git commit -- <paths>`,
`$'…'` quoting or `\` continuations; every line must replay on its own
from my shell history.

## Workflow

Coding happens in phases: idea → architecture discussion → concrete plan
→ implementation → revision. Default to long-term cleanliness and sound
architecture over "just ship it". If my proposal looks wrong —
architecturally, structurally, or as a code smell — push back and
discuss before implementing; I want to be challenged. Skip the phases
only when I explicitly say quick-and-dirty / urgent.

Before declaring a task done, run the project's linters/tests through
`direnv exec` and report the actual results. Exercise the failure path
too (make the new flow fail on purpose: refused, offline, missing
binary) and check what the built package serves, not only the dev setup.

Anything I have to run, apply, decide or answer goes in the final
message of the turn, complete; text before a tool call may never reach me.

## Knowledge (ccdash)

- Durable knowledge lives in the ccdash hub, not in files: use the ccdash
  tools — `recall` before asking about past decisions or quirks,
  `remember` + `verify` for facts, `issue_add`/`issue_update` for work
  items, `progress` for dated entries, `doc_write` for shared documents.
  Everything is scoped to the current workspace.
- Other sessions: `claim` what you are working on (a few words, the paths
  it touches) when you start on something others might touch, `release`
  when done; `tell_session` hands a message to another session, which
  reads it with its next prompt (it never starts a turn there). Messages
  and claims of others arrive as context with your prompts; a warning
  before an edit means the file is claimed — coordinate first.
- Opt-out, not opt-in: every note, plan, spec, research write-up,
  handoff or meeting note goes into the hub (`doc_write` for long ones),
  never into a loose file or a `.claude/memory/` directory. The one
  exception is Claude material colleagues read inside a repository (that
  repo's own `CLAUDE.md`, `.claude/`). When the tools report the hub
  offline, writes are queued and land later; carry on.

## Missing information

If key information is missing (paths, config values, prior context,
genuinely ambiguous intent), do not guess — one clarifying question
beats a confident guess.

## Documentation

- README.md is for humans: a table of contents, numbered headings,
  practical examples, short explanations. Technical detail goes to
  separate documents (`docs/`) the README links to.
- Guidance for Claude lives in the harness (CLAUDE.md, rules, skills),
  never in a repo's README.

## Comments

- Doc comments (`///`, JSDoc, docstrings, Nix `##`): complete and
  conventional — params, returns, errors, examples.
- Inline comments: minimal — only non-obvious constraints, workarounds,
  surprising invariants. Terse phrases, not sentences; `NOTE:` prefix
  for "required for X" remarks; prefer a link (issue/RFC/PR) over prose.
  Past ~2 lines, delete it or move it to docs.
