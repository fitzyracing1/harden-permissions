# harden-permissions

Find and fix missing or overly broad `permissions:` in GitHub Actions workflows. Use it as a **GitHub Action**, a **pre-commit hook**, or a **CLI**. Standard library only, no dependencies, and it needs only `contents: read`.

It generalizes the "Harden GitHub Actions permissions" fixes from Joshua Almeida's NASA and PayPal CI pull requests.

## Install and use

### 1. GitHub Action

```yaml
name: Permissions
on: [push, pull_request]

permissions:
  contents: read

jobs:
  harden:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - uses: fitzyracing1/harden-permissions@v0.1.0
```

Show the proposed fix as a diff (nothing is written), or only report without failing:

```yaml
      - uses: fitzyracing1/harden-permissions@v0.1.0
        with:
          mode: diff          # check (default) | diff
          path: .github/workflows
          fail-on: never      # findings (default) | never
          sponsor-note: true  # one quiet line at the end of the job summary
```

| Input | Default | What it does |
|---|---|---|
| `mode` | `check` | `check` reports findings as annotations. `diff` also prints the proposed additions. The action never writes files. |
| `path` | `.github/workflows` | Repo root, a workflows directory, or one workflow file |
| `fail-on` | `findings` | `findings` fails the step when there are findings (advisories never fail it). `never` only reports (annotations become warnings). |
| `sponsor-note` | `true` | Adds one quiet sponsor line at the end of the job summary. It never appears in annotations or CLI output and never affects the result. |

| Output | What it is |
|---|---|
| `findings` | Number of findings (missing top-level `permissions:`) |
| `advisories` | Number of advisory notes (existing broad scopes). They never fail the step. |
| `result` | `pass` or `findings` |

### 2. pre-commit

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/fitzyracing1/harden-permissions
    rev: v0.1.0
    hooks:
      - id: harden-permissions        # check; fails on findings
      # - id: harden-permissions-fix  # optional: rewrites local files to least privilege
```

```sh
pre-commit install
```

The fix hook changes your local files and then fails so you review the change with `git diff` before committing.

### 3. CLI (pipx, no clone)

```sh
pipx run --spec git+https://github.com/fitzyracing1/harden-permissions harden-permissions check
pipx run --spec git+https://github.com/fitzyracing1/harden-permissions harden-permissions diff
pipx run --spec git+https://github.com/fitzyracing1/harden-permissions harden-permissions fix
```

Until this is merged, add `@v0.1.0` to the git URL: `git+https://github.com/fitzyracing1/harden-permissions@v0.1.0`.

| Command | What it does |
|---|---|
| `check` | Report findings and advisories. Exit 1 on findings. `--json`, `--github` (annotations), `--warn-only`, `--strict` (advisories also fail). |
| `diff` | Print the proposed additions as a unified diff. Writes nothing. Files that need manual review are listed on stderr. |
| `fix` | Write the additions to local files. Additive only. Review with `git diff`. |

The CLI and hooks never push and never open pull requests.

## What it flags

Findings (fail the check):

- `missing`: no top-level `permissions:` (the `GITHUB_TOKEN` gets the repo/org default, which may be read/write).

Advisories (reported, never fail the check unless `--strict`, never rewritten by `fix`):

- `write-all` / `read-all`: every scope granted.
- `broad-write`: a `write` scope that no step in that workflow or job is recognised as needing. Recognition is heuristic (it can't see inside reusable workflows, OIDC publishing, and so on), so verify by hand before narrowing.

## What the fix does

`diff` and `fix` only **add** missing permissions. They never remove or narrow anything a workflow already declares:

- Existing `permissions:` blocks are never touched: not `write-all`, not `permissions: {}`, not write scopes (`id-token`, `packages`, `contents`, …), not extra read scopes, at the top level or in a job.
- Jobs that call a reusable workflow (`uses:` at job level) are never touched.
- When the top-level block is missing, it adds `permissions: contents: read`, plus a job-level block for jobs without their own that clearly need write, for example:
  - releases, release asset uploads, `git push`, auto-commit, `gh pr merge` → `contents: write`
  - `actions/deploy-pages` → `pages: write`, `id-token: write`
  - PR comment actions, `gh pr comment` → `pull-requests: write`
  - `github/codeql-action/analyze` → `security-events: write`
- **Skips the file and says so** ("needs manual review, not changed") when a top-level `contents: read` could narrow a job it can't analyse: a job without its own block that calls a remote reusable workflow (or a local one that declares/needs writes), or that uses `GITHUB_TOKEN` / `gh` in a way it can't classify. It prefers skipping to guessing.
- Edits are text-based, so comments and formatting are kept. Running it twice changes nothing the second time.

## Fixtures and the meza difference

Tests use before/after copies of the workflows from the NASA hardening PRs (ncompare #377, meza #78, bplib #268) and the PayPal CI PRs, plus synthetic release, Pages and PR-comment cases. A second set, `tests/fixtures/regression/`, holds real workflows from cnpmcore, moveit2, prometheus-operator, adapttable and nightshift that an earlier version wrongly narrowed, with tests asserting `fix` never removes a scope from any fixture.

**Deliberately stricter than Joshua's NASA meza PR (#78):** for `generate-sbom.yml`, that PR set top-level `contents: write`. This tool keeps the top level at `contents: read` and grants `contents: write` only on the job that runs `git push`. The test asserts this difference.

## Permissions

Only `contents: read` is needed. Nothing is pushed, commented on, or uploaded, and no secrets are read.

## Support

This project is free, and its license stays as is. Support it through [GitHub Sponsors](https://github.com/sponsors/fitzyracing1):

- **$5/month Backer**
- **$15/month Insider**
- **$25 one-time**
- **$49/month lit-fixer Pro**
- **$100/month Team**
- **$199/month lit-fixer Team**
- **$400/month Guardrail Partner**

## License

MIT © 2026 Joshua Almeida
