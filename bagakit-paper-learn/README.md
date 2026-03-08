# bagakit-paper-learn

AI-assisted paper learning skill with a three-round workflow and an explicit study workspace.

## Key rule

Do not store paper-learning state inside the installed skill directory. Use a separate `study-root`.
The study workspace is Git-backed by default; `init-paper.sh` will initialize Git in `study-root` when needed.

## Main commands

```bash
bash scripts/validate-skill.sh

bash scripts/init-paper.sh \
  --study-root ~/paper-learn \
  --domain llm-systems \
  --direction memory \
  --paper "Mem0"

bash scripts/new-round.sh \
  --paper-dir ~/paper-learn/llm-systems/memory/mem0 \
  --current-round 1

bash scripts/bagakit-scripts.sh status \
  --paper-dir ~/paper-learn/llm-systems/memory/mem0

bash scripts/graduation-test.sh \
  --paper-dir ~/paper-learn/llm-systems/memory/mem0

git -C ~/paper-learn status --short
```

## Package

```bash
make package-skill
```

## Validate

```bash
make validate
```
