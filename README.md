한국어 | [English](README.en.md)

# gpt-review-plugin

push 전(pre)과 PR 오픈 시(post), 두 단계로 코드를 자동 리뷰하는 Claude Code 플러그인입니다.

- **pre — push 전 게이트**: `git push` 시 base 브랜치 대비 diff를 헤드리스 Claude(`claude -p`)로 리뷰하고, `FAIL` 판정이면 push 자체를 막습니다.
- **post — PR 리뷰**: PR이 열리거나 업데이트되면 GitHub Actions가 GPT로 diff를 리뷰해 Risk Score 코멘트를 남기고 `risk:*` 라벨을 붙입니다.

## 설치

```
claude plugin marketplace add apinkpanda722/gpt-review-plugin
claude plugin install gpt-review@gpt-review-plugin --scope project
```

설치 후 Claude Code 세션을 새로 시작하면 `SessionStart` 훅이 아래 파일들을 프로젝트에 자동으로 심습니다.

- `.github/workflows/gpt-pr-review.yml`
- `.github/scripts/gpt-review.mjs`
- `.githooks/pre-push` (및 `git config core.hooksPath .githooks`)

**이미 같은 경로에 파일이 있으면 절대 덮어쓰지 않고 건너뜁니다.** 플러그인이 마지막으로 설치한 파일의 해시를 기록해두고, 그 이후로 아무도 손대지 않은 파일만 최신 버전으로 갱신합니다. 원래 있던 파일이거나 직접 수정한 파일은 그대로 유지됩니다.

## 사전 준비: OPENAI_API_KEY

post 단계(GitHub Actions)가 동작하려면 리뷰 대상 저장소에 `OPENAI_API_KEY` secret이 필요합니다.

```
gh secret set OPENAI_API_KEY --repo <owner>/<repo>
```

pre 단계(pre-push 훅)는 로컬에 설치된 `claude` CLI를 그대로 사용하므로 별도 키가 필요 없습니다.

## 동작 원리

### pre-push 훅

`origin/<base>` 대비 `git diff`를 뽑아 다음 형식의 프롬프트로 `claude -p`에 보냅니다.

```
검토가 끝나면 마지막 줄에 정확히 아래 형식으로 출력:
VERDICT: PASS
또는
VERDICT: FAIL
```

`VERDICT: FAIL`이면 훅이 `exit 1`을 반환해 `git push`가 실패합니다. 급하게 우회해야 하면 `git push --no-verify`.

base 브랜치는 `GPT_REVIEW_BASE_BRANCH` 환경변수로 바꿀 수 있습니다 (기본값 `main`).

### GitHub Actions 워크플로우

`pull_request_target` 트리거를 사용합니다. PR head가 아니라 항상 **base 브랜치의 신뢰된 코드**로 `npm ci`와 리뷰 스크립트를 실행합니다 — PR이 리뷰 스크립트나 `package.json`의 설치 스크립트를 수정해서 `OPENAI_API_KEY`/`GITHUB_TOKEN`에 접근하는 걸 막기 위함입니다. 리뷰 대상 diff 자체는 GitHub API로 별도 조회합니다.

같은 저장소 브랜치에서 올라온 PR만 리뷰합니다 (fork PR 지원은 범위 밖).

`pull_request_target`은 **base 브랜치에 있는 워크플로우 정의**를 기준으로 실행되므로, 이 플러그인을 처음 설치한 뒤에는 워크플로우 파일이 base 브랜치(main)에 한 번 머지되어 있어야 실제로 트리거됩니다.

### 모델

기본 모델은 `gpt-5.6-terra`입니다. `.github/workflows/gpt-pr-review.yml`의 `OPENAI_MODEL` 값을 본인 계정에서 접근 가능한 모델 ID로 바꾸세요.

## 알려진 제약

- Auto-merge는 구현되어 있지 않습니다. `risk:low` 라벨은 사람이 참고할 설명일 뿐, 자동으로 병합하지 않습니다.
- pre-push 리뷰는 diff 텍스트만 보고 판단하며 도구를 사용하지 않습니다 (프로젝트 전체 맥락은 보지 않음).
