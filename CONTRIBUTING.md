# Contributing

**English** | [ไทย](CONTRIBUTING.th.md)

Thanks for helping. This is a small tool that deletes things from people's disks, so the bar is: **never make it more dangerous**.

## Ground rules

- Destructive actions must have a dry run and must not run by default.
- Anything that can lose user data (Downloads, Docker volumes, pinned SDK versions, running apps' data) stays manual-only.
- Report real, measured numbers. Do not put personal project names, usernames or absolute home paths in docs or examples: use `~/Projects/my-app`, `$HOME`, `<project>`.
- Keep the English and Thai docs in sync (`README.md` / `README.th.md`, `docs/*.md` / `docs/*.th.md`). If you cannot write Thai, say so in the PR and a maintainer will help.

## Layout

```
scripts/report/   Python 3 report scripts (stdlib only)
scripts/clean/    bash clean scripts (must work on macOS bash 3.2)
DiskCleanUI/      SwiftUI menu-bar app (Swift package)
docs/             reference docs
```

## Checks to run before a PR

```bash
python3 -m py_compile scripts/report/*.py
shellcheck scripts/clean/*.sh            # brew install shellcheck
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry run must delete nothing
cd DiskCleanUI && swift build            # or: bash make_app.sh
```

CI runs the same checks on every push and pull request.

## Pull requests

- One logical change per PR; describe what you measured or tested.
- Update `CHANGELOG.md` under `[Unreleased]`.
- Follow `.editorconfig`.

## Reporting bugs

Use the issue templates. Include your macOS version, chip, and the exact command. Redact paths you do not want public.
