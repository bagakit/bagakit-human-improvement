---
name: bagakit-paper-learn
description: Use when the user wants to study one paper through a three-round AI-assisted loop that builds a paper skeleton, tracks personal diagnostics, preserves raw transcript, and ends with a graduation test in a separate study workspace.
---

# Bagakit Paper Learn

Turn one paper into a durable learning workspace instead of a one-shot summary.

## Purpose

- Run a three-round paper-learning loop with explicit entry gates and outputs.
- Keep learning state resumable through `session.md`, `personal-report.md`, and `raw-transcript.md`.
- Keep user study data outside the installed skill directory by writing into a chosen `study-root`.
- Bind the study workspace to Git by default so each round has cheap version history.
- Preserve a graduation path that updates a cross-paper `learner_profile.md`.

## When to Use This Skill

- The user uploads a paper PDF and wants to learn it, not just summarize it.
- The user wants a repeatable paper-reading workflow with checkpoints and resume support.
- The user wants paper understanding to feed a longer-term learning profile.

## When NOT to Use This Skill

- The user only needs a quick abstract-level summary.
- The user needs a literature survey across many papers instead of one-paper deep learning.
- The user needs writing/publishing help for an article or report rather than a study loop.

## Input Contract

- Required:
  - One paper identifier: title, PDF, or stable notes.
  - One explicit `study-root` path, or clear approval to use the current working directory.
- Strongly recommended:
  - Proposed `domain` and `direction` classification.
  - Learner background and target research direction.
- Optional:
  - Existing paper workspace to resume.
  - Original PDF path to copy into the paper workspace.

## Output Routes and Default Mode

- Deliverable archetype: paper-learning workspace bootstrap plus round progression.
- Action handoff:
  - `study-root/<domain>/<direction>/<paper-slug>/session.md`
  - `study-root/<domain>/<direction>/<paper-slug>/skeleton.md`
  - `study-root/<domain>/<direction>/<paper-slug>/personal-report.md`
  - `study-root/<domain>/<direction>/<paper-slug>/raw-transcript.md`
  - `study-root/<domain>/<direction>/<paper-slug>/graduation-test.md`
- Memory handoff:
  - `study-root/learner_profile.md`
- Archive:
  - `study-root/<domain>/<direction>/<paper-slug>/rounds/round-N/*.snapshot.md`
- Default mode:
  - Use explicit `--study-root`.
  - Ensure `study-root` is inside a Git work tree; initialize one at `study-root` if absent.
  - Never write ongoing paper-study state into the installed skill payload directory.

## Workspace Contract

```text
<study-root>/
├── learner_profile.md
└── <domain>/
    └── <direction>/
        └── <paper-slug>/
            ├── original.pdf              # optional but preferred
            ├── session.md
            ├── skeleton.md
            ├── personal-report.md
            ├── raw-transcript.md
            ├── graduation-test.md
            ├── materials/
            └── rounds/
                ├── round-1/
                ├── round-2/
                └── round-3/
```

## Workflow

1. Validate the skill payload and target workspace.

```bash
bash scripts/validate-structure.sh --study-root <study-root>
```

2. Initialize the paper workspace and bootstrap `learner_profile.md` if missing.

```bash
bash scripts/init-paper.sh \
  --study-root <study-root> \
  --domain <domain> \
  --direction <direction> \
  --paper "<paper-title>" \
  [--pdf <path-to-pdf>] \
  [--background "<learner-background>"] \
  [--goal "<research-goal>"]
```

- If `study-root` is not already versioned, initialize Git there.
- Treat the Git history of `study-root` as the default round-level archive in addition to snapshot files.

3. Round 1: build `skeleton.md` and seed `personal-report.md`.
- Output:
  - core problem
  - intuitive solution idea
  - 1-2 key mechanisms
  - experimental conclusion
- Gate:
  - ask 3 checkpoint questions
  - pass when learner gets at least 2/3

4. Round 2: read core sections with active questioning.
- Cover `Introduction`, key `Method` sections, and `Limitation/Conclusion`.
- Record complete dialogue in `raw-transcript.md`.
- Update `personal-report.md` with four-quadrant observations.
- Gate:
  - ask 3 mechanism-depth questions
  - pass when learner gets at least 2/3

5. Round 3: force internalization by teach-back.
- Learner explains the paper in their own words.
- Agent acts as a skeptical reviewer and attacks weak reasoning.
- Update `personal-report.md` with diagnosis:
  - `忽略`
  - `困难`
  - `过于自信`
  - `真正掌握`

6. Graduation.

```bash
bash scripts/graduation-test.sh --paper-dir <paper-dir>
```

- Use 10 hard questions across:
  - boundary conditions
  - related-paper differences
  - experiment weaknesses
  - improvement directions
  - relevance to learner's direction
- Pass threshold: `8/10`
- Graduation hard gate:
  - no unresolved `{{...}}` placeholders in required study artifacts
  - all 10 scores are filled in `graduation-test.md`
- If passed, update `study-root/learner_profile.md` automatically.
- If failed, keep the paper in remediation state and do not promote it into the completed-paper record.

7. Preserve resume state at the end of every round.
- Always update `session.md` before stopping.
- Use `bash scripts/bagakit-scripts.sh status --paper-dir <paper-dir>` to inspect current state.

## Command Contracts

- `scripts/init-paper.sh`
  - bootstrap one paper workspace under a chosen `study-root`
  - create `learner_profile.md` when missing
  - initialize Git in `study-root` when no work tree exists yet
- `scripts/new-round.sh`
  - archive current round snapshots
  - prepare a fresh `raw-transcript.md` for the next round
- `scripts/validate-structure.sh`
  - validate required skill assets
  - validate an optional `study-root` and/or `paper-dir`
- `scripts/graduation-test.sh`
  - verify graduation artifact exists
  - finalize result from scored answers
  - update `learner_profile.md` on pass
- `scripts/bagakit-scripts.sh`
  - unified dispatcher for `init`, `new-round`, `validate`, `graduate`, `status`, `profile`, and `commit`

## Fallback Path

- If `domain` or `direction` is unclear, propose one concise classification with reason and continue after confirmation.
- If the user only has a PDF and no study workspace yet, default `study-root` to the current working directory only after explicit confirmation.
- If the paper is too hard for one pass, stop at diagnosis, update `session.md`, and open a补强 round instead of forcing graduation.

## References

- `templates/session.md.tpl`
- `templates/skeleton.md.tpl`
- `templates/personal-report.md.tpl`
- `templates/raw-transcript.md.tpl`
- `templates/graduation-test.md.tpl`
- `templates/learner_profile.md.tpl`

## `[[BAGAKIT]]` Footer

```text
[[BAGAKIT]]
- PaperLearn: Stage=<bootstrap|round1|round2|round3|graduate>; Gate=<pass|fail>; Evidence=<session/report/test>; Next=<next deterministic action>
```
