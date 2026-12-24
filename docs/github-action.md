# Kurkik Review on pull requests: the GitHub Action and `kurkikr diff`

The action reviews each pull request's messaging code and posts **one comment**, which every later run updates in
place. The comment has two parts:

1. **Messaging API changes** against the target branch: APIs added, removed, changed or moved, the channels whose
   producers or consumers changed, and inspection findings that are new or fixed.
2. **Inspections** on the pull request's code, in the same format as `inspections.md`: a count by severity, then the
   findings file by file, grouped by framework and protocol. This part is folded.

The same text goes to the job summary, and the reports are uploaded as an artifact.

- [Setup](#setup)
- [Code scanning](#code-scanning)
- [Reusable workflow](#reusable-workflow)
- [License](#license)
- [Inputs and outputs](#inputs-and-outputs)
- [How it works](#how-it-works)
- [`kurkikr diff`](#kurkikr-diff)
- [How an API is identified](#how-an-api-is-identified)
- [`diff.json`](#diffjson-schema-kurkikr-diffv1)
- [Pull requests from forks](#pull-requests-from-forks)
- [Failure modes](#failure-modes)
- [Known limitations](#known-limitations)

## Setup

Add `.github/workflows/kurkik-review.yml` (also in [examples/kurkik-review.yml](examples/kurkik-review.yml)):

```yaml
name: Kurkik Review

on:
  pull_request:

permissions:
  contents: read        # check out the code and fetch the base commit
  pull-requests: write  # create and update the comment

concurrency:
  group: kurkik-review-${{ github.event.pull_request.number }}
  cancel-in-progress: true

jobs:
  kurkik-review:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4   # depth 1 is enough: the action fetches the base commit itself
      - uses: kurkik/kurkik-review@master   # pin a release tag or a commit once there is one
        with:
          license-key: ${{ secrets.KURKIK_REVIEW_LICENSE_KEY }}
```

That is all the setup there is: a license key in a repository secret, and no broker, no build of the project, no JVM
and no Python.

### Permissions

| Permission | Why |
|---|---|
| `contents: read` | `actions/checkout`, and `git fetch` of the base commit |
| `pull-requests: write` | list, create and update the PR's comment (they are issue comments on the pull request) |
| `security-events: write` | only with `upload-sarif: true`: [code scanning](#code-scanning) |
| `actions: read` | only with `upload-sarif: true` in a private repository |

Without `pull-requests: write` the comment step fails with a warning, and the job still passes. With `comment: false`
only `contents: read` is needed.

### Examples

A project in a sub-directory, a package left out, and the job failing on new errors:

```yaml
      - uses: kurkik/kurkik-review@master
        with:
          license-key: ${{ secrets.KURKIK_REVIEW_LICENSE_KEY }}
          path: services/billing
          exclude: |
            src/main/java/com/acme/legacy/
            broken/
          fail-on: new-errors
```

Two services in one repository: run the action twice, each with its own `path` and `artifact-name`. Both runs update
the same comment, so use separate jobs or workflows if you want one comment per service. One comment per path is a
known limitation.

## Code scanning

With `upload-sarif: true` the findings also go to GitHub code scanning: they are listed under the repository's Security
tab, and a pull request shows the ones it introduces on the changed lines. Code scanning is available for public
repositories, and for private ones with GitHub Code Security.

### Turn it on

Until the first upload, the repository's **Security** tab shows **Code scanning alerts • Needs setup**. To set it up with
Kurkik Review:

1. **Private repositories only:** in **Settings → Advanced Security**, enable **GitHub Code Security**.
2. In **Settings → Secrets and variables → Actions**, add the repository secret `KURKIK_REVIEW_LICENSE_KEY` with your
   license key.
3. In the **Actions** tab, choose **New workflow**, then **set up a workflow yourself**. Paste the
   [reusable workflow](#reusable-workflow) example, save it as `.github/workflows/kurkik-review.yml` and commit it to
   the default branch.
4. When that run finishes, the findings are under **Security → Code scanning**.

Kurkik Review is not among the workflows GitHub suggests under **New workflow**, so add the file yourself. CodeQL,
which the setup page offers, is a separate scanner: Kurkik Review does not need it.

### With the action

```yaml
on:
  pull_request:
  push:
    branches: [main]      # the default branch: what a pull request's findings are compared with

permissions:
  contents: read
  pull-requests: write
  security-events: write
  actions: read         # private repositories

jobs:
  kurkik-review:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: kurkik/kurkik-review@master
        with:
          license-key: ${{ secrets.KURKIK_REVIEW_LICENSE_KEY }}
          upload-sarif: true
```

- Run the workflow on pushes to the default branch too. Without that analysis GitHub cannot tell which findings a pull
  request introduces. A `push` run posts no comment.
- If the example's `concurrency` group is kept, make it `kurkik-review-${{ github.event.pull_request.number || github.ref }}`.
- When the action runs on several paths, give each run its own `sarif-category`, or each upload replaces the other's.
- A failed upload is a warning, and the job still passes.

## Reusable workflow

The same review as one job: it checks out the code and runs the action, with `upload-sarif` on.

```yaml
name: Kurkik Review

on:
  pull_request:
  push:
    branches: [main]

jobs:
  kurkik-review:
    permissions:
      contents: read
      pull-requests: write
      security-events: write
      actions: read         # private repositories
    uses: kurkik/kurkik-review/.github/workflows/review.yml@master   # or a release tag
    secrets:
      license-key: ${{ secrets.KURKIK_REVIEW_LICENSE_KEY }}
    with:
      fail-on: new-errors
```

- The job has the permissions the calling job gives it, so give all of those above.
- A release tag of the workflow runs the action of the same release.
- Inputs: `runs-on` (default `ubuntu-latest`), `path`, `exclude`, `base-ref`, `comment`, `fail-on`, `version`,
  `upload-sarif` (default `true`), `sarif-category`, `upload-artifact`, `artifact-name`. Secrets: `license-key`,
  `license-lease`. See [Inputs and outputs](#inputs-and-outputs).
- Outputs: `api-changes`, `findings`, `new-findings`, `new-errors`, `comment-url`.
- To add steps to the job, such as the license cache, use the action instead.

## License

Kurkik Review is paid; [the 14-day trial](https://buy.polar.sh/polar_cl_3Vb9TpnUbpRkl22SIQ18TrdDJP5ovgSgxy2RR0HNnWr)
gives a real key. Store the key (`KURKIK-REVIEW-…` or `KURKIK-ALL-…`) as a repository or organization secret and pass
it as `license-key`, or set `KURKIK_REVIEW_LICENSE_KEY` (or `KURKIK_LICENSE_KEY`) in the job's `env`. The run asks the
lease server for a lease, which then works offline until the date in the job log's `Licensed to …` line.

Each run on a fresh runner asks the server once. To ask once per lease instead, cache the lease directory:

```yaml
    env:
      KURKIK_CACHE: ${{ runner.temp }}/kurkik-license
    steps:
      - uses: actions/cache@v4
        with:
          path: ${{ runner.temp }}/kurkik-license
          key: kurkik-license-${{ github.run_id }}
          restore-keys: kurkik-license-
```

A runner with no access to the lease server: get an offline key from [license.pavelon.dev](https://license.pavelon.dev/)
(it asks for your license key), store it as a secret and pass it as `license-lease` (or set
`KURKIK_REVIEW_LICENSE_LEASE`, or `KURKIK_REVIEW_LICENSE_LEASE_FILE` to a file holding it). It is checked on the runner
only, and works until the date `kurkikr license status` shows; then get a new one.

Without a valid license the run stops before any work with exit code 77 and an error annotation, and posts no
comment.

## Inputs and outputs

| Input | Default | Meaning |
|---|---|---|
| `path` | `.` | The project to scan, relative to the repository root |
| `exclude` | | Leave out files whose path contains one of these texts, one per line (`kurkikr -x`) |
| `base-ref` | the PR's base commit | What to compare against: a commit, branch or tag. Outside a pull request with no `base-ref`, only the inspections are reported |
| `comment` | `true` | Post the report as a PR comment, updated in place |
| `github-token` | `github.token` | Token for the comment |
| `fail-on` | `none` | `none`, `new-errors` (an ERROR finding the base did not have), or `api-changes` (any API added, removed, changed or moved). This is checked last, after the comment and the artifact |
| `license-key` | `KURKIK_REVIEW_LICENSE_KEY` / `KURKIK_LICENSE_KEY` from the environment | The license key, from a secret. See [License](#license) |
| `license-lease` | | An offline key, for runners that cannot reach the lease server. See [License](#license) |
| `version` | | The kurkikr release to use, or `latest`. Default: the one that goes with the action |
| `kurkikr-path` | | Use this binary instead of installing a release |
| `upload-sarif` | `false` | Upload the findings to [code scanning](#code-scanning) |
| `sarif-category` | `kurkik-review` | The code scanning category of that upload |
| `upload-artifact` | `true` | Upload `.kurkik-review`-style reports: `diff.json`, `diff.md`, `comment.md`, `inspections.md`, `inspections.sarif`, `apis.md`, `topology.md` |
| `artifact-name` | `kurkik-review` | Change it when the action runs more than once in one workflow run |

| Output | Meaning |
|---|---|
| `api-added`, `api-removed`, `api-changed`, `api-moved` | Counts of APIs by kind of change |
| `api-changes` | The four counts added up |
| `findings` | Findings on the head |
| `new-findings`, `new-errors` | Findings, and ERROR findings, that the base did not have |
| `base-error` | Why the base could not be read; empty when it was read |
| `comment-url` | The comment, when one was posted |
| `report-dir` | Where the reports are |

## How it works

`action.yml` is a **composite** action, made of bash steps, `gh`, `jq` and `git`. All of these are already on GitHub's
runners, so there is no container to pull and no Node build.

1. **Getting kurkikr.** The action downloads the release that goes with its own version, using `install.sh`, which
   checks the checksum and the PGP signature. Use `version` for another release, or `kurkikr-path` to supply a binary.
2. **Choosing the base.** By default it is `github.event.pull_request.base.sha`. If the checkout doesn't have that
   commit (with `actions/checkout`'s default depth of 1, it doesn't), the action fetches that one commit with
   `git fetch --depth=1 origin <sha>`. A branch or tag given in `base-ref` is fetched the same way.
3. **Choosing the head.** The head is whatever is checked out. For a `pull_request` event that is GitHub's merge
   commit, so the diff shows what the pull request changes once it is merged into the current base.
4. **Running the diff.** The action runs this command:

   ```bash
   kurkikr diff -p <path> --base <sha> --allow-missing-base --comment comment.md \
     --link-base https://github.com/<repo>/blob/<head-sha>/<path>/ \
     --base-link-base https://github.com/<repo>/blob/<base-sha>/<path>/
   ```

   kurkikr reads the base with `git archive <sha> | tar -x` into a temporary directory, without touching the working
   tree. It scans the base from the same sub-directory as the head, then compares the two scans. Links in the comment
   go to the head commit, and links for removed APIs go to the base commit.
5. **Updating the comment.** `scripts/action/upsert-comment.sh` lists the PR's comments (all pages) and looks for one
   whose body starts with `<!-- kurkik-review:comment -->`. If it finds one, it updates it with PATCH. Otherwise it
   creates a new one with POST.
6. The same text goes to `$GITHUB_STEP_SUMMARY`, the reports are uploaded, and `fail-on` is checked last.

The comment looks like this:

> ### Messaging API changes
>
> **1 added · 1 removed · 2 changed · 1 moved**
>
> #### Changed
>
> | Protocol | Operation | Channels | Declared by | Where | What changed |
> |---|---|---|---|---|---|
> | Apache Kafka | ⬇ receive | `orders.v2` | `@KafkaListener` | OrderListener.on() | channels: `orders.v1` → `orders.v2`<br>attributes.containerFactory: `kafkaFactory` → `batchFactory` |
>
> ### Inspections: 🔴 1 (1 new, 0 fixed)
>
> ▸ Findings by file

## `kurkikr diff`

The command works on its own too, locally or in any CI:

```bash
kurkikr diff --base origin/main             # against a git ref, read with git archive
kurkikr diff --base-path ../shop-main       # against another checkout on disk
kurkikr diff --base main --format json      # md | json | both (default)
kurkikr diff --base main --comment pr.md    # also write the PR comment body
kurkikr diff --base main --exit-code        # exit 2 when any API changed
```

| Option | Effect |
|---|---|
| `--base <ref>` | Compare with this commit, branch or tag of the repository the project is in |
| `--base-path <dir>` | Compare with a directory instead |
| `--format md\|json\|both` | Which of `diff.md` and `diff.json` to write next to the other reports (`-o`, default `.kurkik-review/`) |
| `--comment <file>` | Write the PR comment: the API changes, then the head's `inspections.md`, folded, cut to fit GitHub's 65,536-character limit |
| `--link-base <url>` | Prefix for links to the head's files, in every report (this is a global option) |
| `--base-link-base <url>` | Prefix for links to the base's files. Without it, base locations are printed as text |
| `--allow-missing-base` | If the base can't be read, or none was given, still write the reports and say why, instead of failing |
| `--exit-code` | Exit 2 when an API was added, removed, changed or moved |

The usual options (`-p`, `-o`, `-x`, `--no-write`, `--no-color`) work the same as for the other commands. `-x` applies
to both sides.

## How an API is identified

An API is identified by **the code that declares it**, not by its channel:

> protocol · kind (send or receive) · the annotation or call that declares it (`@KafkaListener`,
> `KafkaTemplate.send`, `@broker.subscriber`) · the method it is in (`com.acme.OrderListener#on/1`)

A class-level listener uses its class in place of the method. A FastStream publisher object uses its file and
variable name. Line numbers and file paths are **not** part of the identity.

Pairing runs in three passes:

1. **Same identity.** If one method has several APIs with the same identity, for example three `KafkaTemplate.send`
   calls, they are paired first by equal channels and then in source order. Inserting a new send above two existing
   ones reports one addition, not three changes. A pair that differs in any field is **changed**.
2. **Moved.** A left-over API on the base side and a left-over API on the head side are paired when their protocol,
   kind, declaring annotation or call, channels and payload are all equal. That is a method or class renamed, or moved
   to another class, with the API kept. The entry's first change is `id`, from the old identity to the new one. Any
   other field that differs (group, attributes) is listed after it.
3. Everything else is **added** or **removed**.

What that means in practice:

| The change | Reported as |
|---|---|
| A listener's topic `orders.v1` → `orders.v2` | changed: `channels` |
| The same topic, but the property behind `${topics.orders}` changed in `application.yml` | changed: `channels` (the head's channel shows `source: placeholder:topics.orders`) |
| `"orders"` replaced by `Topics.ORDERS`, which has the same value | changed: `channels.source` |
| `groupId`, `containerFactory`, `concurrency`, `id`, … | changed: `group`, `attributes.<name>` |
| The payload parameter's type | changed: `payload` |
| `@SendTo` added, or its target changed | changed: `reply`, `reply.channels`, `reply.via`, `reply.payload` |
| A plain send changed to a request/reply call | changed: `request_reply` |
| Method `onRefund` renamed `handleRefund` | moved |
| Code moved within its file, or the file moved | nothing |
| A method renamed **and** its topic changed | removed + added: kurkikr doesn't guess |
| `@KafkaListener` replaced by `@RabbitListener` | removed + added: the protocol is part of the identity |

The fields compared are those the model holds:
- channels, with each channel's resolved name, written text and source;
- group, payload, reply, request/reply, and handler;
- each attribute the framework marker captures. For Spring these are `@KafkaListener`'s `id`, `containerFactory` and
  `concurrency`, and the equivalents for RabbitMQ, JMS, Pulsar and SQS. For FastStream they include `batch`, `qos`,
  `pattern`, `stream`, `maxlen` and the router prefix.

The **Channels** section is computed separately, per protocol and channel name. It lists channels that appeared,
disappeared, or whose roles (`consumed`, `produced`, `replied to`) changed. For example, a channel the head still
consumes but no longer produces is listed there.

**Findings** are new or fixed by file, rule and message, so a finding whose line moved is neither.

## `diff.json` (schema `kurkikr-diff/v1`)

The file is sorted, contains no timings, and the same inputs give the same bytes. `null` means "cannot say" or "not
on this side".

```jsonc
{
  "schema": "kurkikr-diff/v1",
  "project": "shop",
  "base": { "label": "4f1c…", "commit": "4f1c…", "endpoints": 12, "findings": 3, "files_parsed": 40, "parse_errors": [] },
  "head": { "label": "HEAD", "commit": "9a0e…", "endpoints": 13, "findings": 4, "files_parsed": 41, "parse_errors": [] },
  "base_error": null,                        // or why the base could not be read; then nothing below is compared
  "summary": { "added": 1, "removed": 1, "changed": 2, "moved": 1,
               "channels_added": 3, "channels_removed": 3, "channels_changed": 0,
               "findings_new": 1, "findings_fixed": 0 },
  "apis": [ {
      "change": "changed",                   // added | removed | changed | moved
      "id": "kafka:receive:com.acme.OrderListener#on/1:@KafkaListener#0",
      "protocol": "kafka", "kind": "receive", "framework": "Spring", "declared_by": "@KafkaListener",
      "base": { /* Api */ }, "head": { /* Api */ },    // null on the side that does not have it
      "changes": [ { "field": "channels", "base": ["orders.v1"], "head": ["orders.v2"] },
                   { "field": "attributes.containerFactory", "base": "kafkaFactory", "head": "batchFactory" } ]
  } ],
  "channels": [ { "change": "added", "protocol": "kafka", "channel": "orders.v2", "base_roles": [], "head_roles": ["consumed"] } ],
  "findings": { "new": [ { "file": "…", "line": 9, "severity": "ERROR", "inspection": "KafkaListener",
                           "rule": "kafka.listener.concurrency-not-an-integer", "message": "…" } ],
                "fixed": [] }
}
```

`Api` is `{ channels: [{ name, written, resolved, source }], group, payload, reply: { protocol, channels, via, payload },
request_reply, handler, attributes: { name: value }, method, location: { file, line, class, function } }`.

`source` is one of: `literal`, `constant:<name>`, `placeholder:<key>`, `expression`, `template-default`, `reply-to`,
`setting:<field>`.

Fields may be added within `v1`. A field will only be removed or have its meaning changed under a new `schema`.

## Pull requests from forks

On `pull_request` events from a fork, GitHub gives the workflow a read-only token. The comment step then logs a
warning, and the job summary and artifact still carry the report.

To comment on pull requests from forks too, run the workflow on `pull_request_target` and check out the PR's head
explicitly:

```yaml
on:
  pull_request_target:

permissions:
  contents: read
  pull-requests: write

jobs:
  kurkik-review:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          ref: ${{ github.event.pull_request.head.sha }}
          persist-credentials: false
      - uses: kurkik/kurkik-review@<pinned-sha>
```

`pull_request_target` runs with a write token in the base repository's context. That is dangerous when a workflow
**builds or runs** the PR's code. kurkikr only reads source files and never runs them, and the action installs kurkikr
from a signed release, not from the PR. That is safe only while **no other step in that job runs anything from
the checkout**, so keep this job to these two steps, and pin the action to a commit. In this mode the head is the PR's
head commit, not a merge commit, so the diff is against the base branch's tip at the time of the event.

## Failure modes

| Situation | What happens |
|---|---|
| The base commit can't be fetched or doesn't exist | The comment still has the inspections. The API section says `No API diff: …` with the reason, and the `base-error` output is set |
| Not a pull request, and no `base-ref` | Inspections only, written to the job summary; no comment |
| Read-only token (forks, missing permission) | A warning; the report is in the job summary and the artifact |
| `upload-sarif` without the permission, or with code scanning off | A warning; the job passes |
| The comment would be longer than 65,536 characters | The folded inspections part is cut first (then the API part, if it alone is too long), with a note pointing to the job summary and the artifact |
| Two pushes in quick succession | Use the `concurrency` group from the example, so the older run is cancelled. Both runs would update the same comment anyway, never adding a second |
| Files with syntax errors | Used as far as they parse, and listed in a note in the comment |
| No license, or one that has expired or ended | An error annotation, exit code 77; no reports and no comment |
| kurkikr cannot be installed, or `git`/`jq`/`gh` are missing | The step fails, and the job with it |

## Known limitations

- **Headers aren't compared.** The model doesn't hold `@Header` parameters or headers set on sends yet, so adding or
  removing one isn't reported. The same is true of the message key type, partitions and other topic settings
  (§7, I-11).
- **Rename plus change.** A method renamed *and* its channel or payload changed in the same pull request is reported
  as one removal and one addition.
- **No severity rules yet.** The diff reports facts. The design's impact rules (I-01 *no longer produced while a
  consumer remains*, I-03 *rename on one side only*, I-05 *consumer group changed*, …) with severities, SARIF and
  suppressions are the next step. `fail-on: api-changes` is deliberately blunt until then.
- **Payloads are compared by type name.** A field added to or removed from `Order` doesn't show (I-06 needs payload
  schemas).
- **One comment per pull request.** Two runs with different `path`s in the same pull request overwrite each other's
  comment.
- **Links** point at the PR's head commit, while the analysis runs on GitHub's merge commit. If the base branch also
  changed a file, a line number in it can be a few lines off.
- **`git archive`** follows `.gitattributes`: files marked `export-ignore` are missing from the base, and Git LFS files
  appear as pointers. Neither normally holds messaging code.
- **Runners.** Linux and macOS. The action does not install kurkikr on Windows.
- **GitHub only.** A GitLab CI component would reuse `kurkikr diff --comment` and needs its own posting script.
- Everything in the README's *Known limits* applies to both sides: for example, Kotlin import aliases, and templates
  that are reached through an untyped factory.
