[한국어](README.md) | English

# gpt-review-plugin

A Claude Code plugin that reviews code automatically at two stages: before push (pre) and when a PR opens (post).

- **pre — pre-push gate**: on `git push`, reviews the diff against the base branch with headless Claude (`claude -p`) and blocks the push itself on a `FAIL` verdict.
- **post — PR review**: when a PR opens or updates, a GitHub Actions workflow has GPT review the diff, posting a Risk Score comment and a `risk:*` label.

## Install

```
claude plugin marketplace add apinkpanda722/gpt-review-plugin
claude plugin install gpt-review@gpt-review-plugin --scope project
```

After installing, the next time you start a Claude Code session, a `SessionStart` hook provisions the following files into the project:

- `.github/workflows/gpt-pr-review.yml`
- `.github/scripts/gpt-review.mjs`
- `.githooks/pre-push` (and `git config core.hooksPath .githooks`)

**Files that already exist at these paths are never overwritten — they're skipped.** The plugin records the hash of the file it last installed; only a file that no one has touched since then gets updated to the latest bundled version. A pre-existing file or one you edited yourself is left exactly as-is.

## Prerequisite: OPENAI_API_KEY

The post stage (GitHub Actions) needs an `OPENAI_API_KEY` secret on the repository being reviewed.

```
gh secret set OPENAI_API_KEY --repo <owner>/<repo>
```

The pre stage (pre-push hook) just uses your locally installed `claude` CLI, so no separate key is needed.

## How it works

### pre-push hook

Computes `git diff` against `origin/<base>` and sends it to `claude -p` with a prompt of this form:

```
When you're done reviewing, print exactly this on the last line:
VERDICT: PASS
or
VERDICT: FAIL
```

On `VERDICT: FAIL`, the hook returns `exit 1`, which fails `git push`. To bypass in an emergency: `git push --no-verify`.

The base branch can be changed via the `GPT_REVIEW_BASE_BRANCH` environment variable (default `main`).

### GitHub Actions workflow

Uses the `pull_request_target` trigger. `npm ci` and the review script always run **trusted code from the base branch**, never the PR head — this prevents a PR from modifying the review script or a `package.json` install script to gain access to `OPENAI_API_KEY` / `GITHUB_TOKEN`. The diff being reviewed is fetched separately via the GitHub API.

Only reviews PRs opened from a branch on the same repository (fork PR support is out of scope).

Because `pull_request_target` runs based on **the workflow definition on the base branch**, after first installing this plugin the workflow file needs to be merged into the base branch (main) once before it will actually trigger.

### Model

The default model is `gpt-5.6-terra`. Change the `OPENAI_MODEL` value in `.github/workflows/gpt-pr-review.yml` to a model ID you have access to.

## Known limitations

- Auto-merge is not implemented. The `risk:low` label is descriptive text for humans only — nothing merges automatically.
- The pre-push review only looks at the diff text and uses no tools (it doesn't see the wider project context).
