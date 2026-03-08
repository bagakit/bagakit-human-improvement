#!/usr/bin/env bash
# bagakit-paper-learn command bundle
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TEMPLATES_DIR="${SKILL_ROOT}/templates"

die() {
  echo "error: $*" >&2
  exit 1
}

usage() {
  cat <<'USAGE'
Usage:
  bash scripts/bagakit-scripts.sh init --study-root <dir> --domain <name> --direction <name> --paper <title> [--pdf <file>] [--background <text>] [--goal <text>]
  bash scripts/bagakit-scripts.sh new-round --paper-dir <dir> --current-round <n>
  bash scripts/bagakit-scripts.sh validate [--study-root <dir>] [--paper-dir <dir>]
  bash scripts/bagakit-scripts.sh graduate --paper-dir <dir>
  bash scripts/bagakit-scripts.sh status --paper-dir <dir>
  bash scripts/bagakit-scripts.sh profile --study-root <dir>
  bash scripts/bagakit-scripts.sh commit [--repo-root <dir> | --paper-dir <dir>] --paper <name> --round <n> --gain <text> --finding <text> --status <text> --next <text>
USAGE
}

abs_path() {
  local path="$1"
  if [[ "$path" == /* ]]; then
    printf "%s\n" "$path"
  else
    printf "%s\n" "$(cd "$PWD" && pwd)/$path"
  fi
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf "%s" "$value"
}

normalize_component() {
  local value
  value="$(trim "$1")"
  value="${value//\//-}"
  [[ -n "$value" ]] || die "empty path component"
  printf "%s" "$value"
}

slugify() {
  local value
  value="$(trim "$1")"
  [[ -n "$value" ]] || die "empty paper title"
  value="$(printf "%s" "$value" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[[:space:]_]+/-/g; s/[^[:alnum:]-]+/-/g; s/-+/-/g; s/^-//; s/-$//')"
  [[ -n "$value" ]] || die "paper title produced empty slug"
  printf "%s" "$value"
}

ensure_skill_assets() {
  local required=(
    "${SKILL_ROOT}/SKILL.md"
    "${TEMPLATES_DIR}/session.md.tpl"
    "${TEMPLATES_DIR}/skeleton.md.tpl"
    "${TEMPLATES_DIR}/personal-report.md.tpl"
    "${TEMPLATES_DIR}/raw-transcript.md.tpl"
    "${TEMPLATES_DIR}/graduation-test.md.tpl"
    "${TEMPLATES_DIR}/learner_profile.md.tpl"
  )
  local path
  for path in "${required[@]}"; do
    [[ -f "$path" ]] || die "missing required skill asset: $path"
  done
}

render_template() {
  local template="$1"
  local output="$2"
  shift 2

  local content
  content="$(cat "$template")"

  while [[ $# -gt 0 ]]; do
    local key="$1"
    local value="$2"
    shift 2
    content="${content//\{\{$key\}\}/$value}"
  done

  printf "%s\n" "$content" > "$output"
}

ensure_learner_profile() {
  local study_root="$1"
  local background="$2"
  local goal="$3"
  local target="${study_root}/learner_profile.md"

  mkdir -p "$study_root"
  if [[ -f "$target" ]]; then
    return 0
  fi

  render_template \
    "${TEMPLATES_DIR}/learner_profile.md.tpl" \
    "$target" \
    "背景" "$background" \
    "目标方向" "$goal" \
    "date" "$(date '+%Y-%m-%d')"
}

ensure_git_workspace() {
  local study_root="$1"
  local gitignore_file="${study_root}/.gitignore"

  if git -C "$study_root" rev-parse --show-toplevel >/dev/null 2>&1; then
    return 0
  fi

  git -C "$study_root" init -q
  if [[ ! -f "$gitignore_file" ]]; then
    cat > "$gitignore_file" <<'EOF'
# bagakit-paper-learn
.DS_Store
EOF
  elif ! grep -Fqx ".DS_Store" "$gitignore_file"; then
    printf "\n# bagakit-paper-learn\n.DS_Store\n" >> "$gitignore_file"
  fi
}

resolve_study_root_from_paper_dir() {
  local paper_dir
  paper_dir="$(abs_path "$1")"
  [[ -d "$paper_dir" ]] || die "paper dir not found: $paper_dir"
  printf "%s\n" "$(cd "$paper_dir/../../.." && pwd)"
}

paper_placeholder_report() {
  local paper_dir="$1"
  python3 - "$paper_dir" <<'PY'
import re
import sys
from pathlib import Path

paper_dir = Path(sys.argv[1])
placeholder = re.compile(r"\{\{[^{}]+\}\}")
files = (
    "session.md",
    "skeleton.md",
    "personal-report.md",
    "graduation-test.md",
)

for name in files:
    path = paper_dir / name
    if not path.is_file():
        continue
    matches = sorted(set(placeholder.findall(path.read_text(encoding="utf-8"))))
    if matches:
        preview = ", ".join(matches[:3])
        print(f"{name}: {len(matches)} unresolved placeholder(s) [{preview}]")
PY
}

session_summary() {
  local session_file="$1"
  python3 - "$session_file" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
lines = path.read_text(encoding="utf-8").splitlines()
keys = ("当前轮次", "上次停点", "下一步", "最后更新")
print("session:")
for line in lines:
    if any(f"**{key}**" in line for key in keys):
        print(f"  {line}")

unresolved = [line.strip() for line in lines if line.lstrip().startswith("- [ ]")]
if unresolved:
    print("unresolved:")
    for item in unresolved:
        print(f"  {item}")

suggestions = [line.strip() for line in lines if line.strip().startswith("建议#")]
if suggestions:
    print("suggestions:")
    for item in suggestions:
        print(f"  {item}")
PY
}

update_session_metadata() {
  local session_file="$1"
  local round="$2"
  local next_step="$3"
  local updated="$4"
  local last_stop="${5:-}"

  python3 - "$session_file" "$round" "$next_step" "$updated" "$last_stop" <<'PY'
import re
import sys
from pathlib import Path

session_file, round_no, next_step, updated, last_stop = sys.argv[1:]
path = Path(session_file)
text = path.read_text(encoding="utf-8")
text = re.sub(r"(?m)^- \*\*当前轮次\*\*：.*$", f"- **当前轮次**：Round {round_no}", text)
text = re.sub(r"(?m)^- \*\*下一步\*\*：.*$", f"- **下一步**：{next_step}", text)
text = re.sub(r"(?m)^- \*\*最后更新\*\*：.*$", f"- **最后更新**：{updated}", text)
if last_stop:
    text = re.sub(r"(?m)^- \*\*上次停点\*\*：.*$", f"- **上次停点**：{last_stop}", text)
path.write_text(text, encoding="utf-8")
PY
}

cmd_init() {
  local study_root=""
  local domain=""
  local direction=""
  local paper=""
  local pdf=""
  local background="待补充"
  local goal="待补充"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --study-root) study_root="${2:-}"; shift 2 ;;
      --domain) domain="${2:-}"; shift 2 ;;
      --direction) direction="${2:-}"; shift 2 ;;
      --paper) paper="${2:-}"; shift 2 ;;
      --pdf) pdf="${2:-}"; shift 2 ;;
      --background) background="${2:-}"; shift 2 ;;
      --goal) goal="${2:-}"; shift 2 ;;
      *) die "unknown init argument: $1" ;;
    esac
  done

  [[ -n "$study_root" && -n "$domain" && -n "$direction" && -n "$paper" ]] \
    || die "init requires --study-root --domain --direction --paper"

  ensure_skill_assets

  study_root="$(abs_path "$study_root")"
  domain="$(normalize_component "$domain")"
  direction="$(normalize_component "$direction")"
  local paper_slug
  paper_slug="$(slugify "$paper")"
  local paper_dir="${study_root}/${domain}/${direction}/${paper_slug}"
  local now
  now="$(date '+%Y-%m-%d %H:%M')"

  ensure_learner_profile "$study_root" "$background" "$goal"
  ensure_git_workspace "$study_root"
  mkdir -p "${paper_dir}/materials" "${paper_dir}/rounds/round-1" "${paper_dir}/rounds/round-2" "${paper_dir}/rounds/round-3"

  render_template "${TEMPLATES_DIR}/session.md.tpl" "${paper_dir}/session.md" \
    "论文名" "$paper" "N" "1" "datetime" "$now"
  render_template "${TEMPLATES_DIR}/skeleton.md.tpl" "${paper_dir}/skeleton.md" \
    "论文名" "$paper" "datetime" "$now"
  render_template "${TEMPLATES_DIR}/personal-report.md.tpl" "${paper_dir}/personal-report.md" \
    "论文名" "$paper"
  render_template "${TEMPLATES_DIR}/raw-transcript.md.tpl" "${paper_dir}/raw-transcript.md" \
    "论文名" "$paper" "N" "1" "datetime" "$now"
  render_template "${TEMPLATES_DIR}/graduation-test.md.tpl" "${paper_dir}/graduation-test.md" \
    "论文名" "$paper"

  if [[ -n "$pdf" ]]; then
    local pdf_abs
    pdf_abs="$(abs_path "$pdf")"
    [[ -f "$pdf_abs" ]] || die "pdf not found: $pdf_abs"
    cp "$pdf_abs" "${paper_dir}/original.pdf"
  fi

  echo "initialized: ${paper_dir}"
  echo "git workspace: $(git -C "$study_root" rev-parse --show-toplevel)"
}

cmd_new_round() {
  local paper_dir=""
  local current_round=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --paper-dir) paper_dir="${2:-}"; shift 2 ;;
      --current-round) current_round="${2:-}"; shift 2 ;;
      *) die "unknown new-round argument: $1" ;;
    esac
  done

  [[ -n "$paper_dir" && -n "$current_round" ]] || die "new-round requires --paper-dir --current-round"
  [[ "$current_round" =~ ^[0-9]+$ ]] || die "--current-round must be an integer"

  paper_dir="$(abs_path "$paper_dir")"
  [[ -d "$paper_dir" ]] || die "paper dir not found: $paper_dir"

  local next_round=$((current_round + 1))
  local snapshot_dir="${paper_dir}/rounds/round-${current_round}"
  local now
  now="$(date '+%Y-%m-%d %H:%M')"
  local paper_name
  paper_name="$(basename "$paper_dir")"

  mkdir -p "$snapshot_dir"
  cp "${paper_dir}/session.md" "${snapshot_dir}/session.snapshot.md" 2>/dev/null || true
  cp "${paper_dir}/personal-report.md" "${snapshot_dir}/personal-report.snapshot.md" 2>/dev/null || true
  cp "${paper_dir}/raw-transcript.md" "${snapshot_dir}/raw-transcript.snapshot.md" 2>/dev/null || true

  render_template "${TEMPLATES_DIR}/raw-transcript.md.tpl" "${paper_dir}/raw-transcript.md" \
    "论文名" "$paper_name" "N" "$next_round" "datetime" "$now"

  if [[ -f "${paper_dir}/session.md" ]]; then
    update_session_metadata \
      "${paper_dir}/session.md" \
      "$next_round" \
      "开始 Round ${next_round} 学习并记录新的追问" \
      "$now" \
      "Round ${current_round} 已归档到 rounds/round-${current_round}"
  fi

  echo "next round ready: ${paper_dir} (round ${next_round})"
}

cmd_validate() {
  local study_root=""
  local paper_dir=""
  local errors=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --study-root) study_root="${2:-}"; shift 2 ;;
      --paper-dir) paper_dir="${2:-}"; shift 2 ;;
      *) die "unknown validate argument: $1" ;;
    esac
  done

  ensure_skill_assets
  echo "ok: skill assets present"

  if [[ -n "$study_root" ]]; then
    study_root="$(abs_path "$study_root")"
    if [[ ! -d "$study_root" ]]; then
      echo "warn: study root does not exist yet: $study_root"
    elif [[ ! -f "${study_root}/learner_profile.md" ]]; then
      echo "warn: learner profile missing and will be created on init: ${study_root}/learner_profile.md"
    else
      echo "ok: learner profile present: ${study_root}/learner_profile.md"
    fi

    if git -C "$study_root" rev-parse --show-toplevel >/dev/null 2>&1; then
      echo "ok: git workspace present: $(git -C "$study_root" rev-parse --show-toplevel)"
    else
      echo "warn: git workspace missing and will be created on init"
    fi
  fi

  if [[ -n "$paper_dir" ]]; then
    paper_dir="$(abs_path "$paper_dir")"
    local required=(
      "${paper_dir}/session.md"
      "${paper_dir}/skeleton.md"
      "${paper_dir}/personal-report.md"
      "${paper_dir}/raw-transcript.md"
      "${paper_dir}/graduation-test.md"
    )
    local path
    for path in "${required[@]}"; do
      if [[ ! -f "$path" ]]; then
        echo "missing: $path" >&2
        errors=$((errors + 1))
      fi
    done
    if [[ -f "${paper_dir}/original.pdf" ]]; then
      echo "ok: original.pdf present"
    else
      echo "warn: original.pdf missing: ${paper_dir}/original.pdf"
    fi

    local placeholder_output
    placeholder_output="$(paper_placeholder_report "$paper_dir")"
    if [[ -n "$placeholder_output" ]]; then
      echo "warn: unresolved placeholders detected"
      printf "%s\n" "$placeholder_output"
    else
      echo "ok: no unresolved placeholders in tracked study docs"
    fi
  fi

  if [[ "$errors" -gt 0 ]]; then
    die "validation failed with ${errors} missing required file(s)"
  fi

  echo "ok: validation passed"
}

cmd_graduate() {
  local paper_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --paper-dir) paper_dir="${2:-}"; shift 2 ;;
      *) die "unknown graduate argument: $1" ;;
    esac
  done

  [[ -n "$paper_dir" ]] || die "graduate requires --paper-dir"
  paper_dir="$(abs_path "$paper_dir")"
  local test_file="${paper_dir}/graduation-test.md"
  [[ -f "$test_file" ]] || die "graduation test not found: $test_file"

  local study_root
  study_root="$(resolve_study_root_from_paper_dir "$paper_dir")"
  local profile_file="${study_root}/learner_profile.md"
  [[ -f "$profile_file" ]] || die "learner profile not found: $profile_file"

  python3 - "$paper_dir" "$study_root" <<'PY'
import re
import sys
from datetime import datetime
from pathlib import Path

paper_dir = Path(sys.argv[1])
study_root = Path(sys.argv[2])
test_file = paper_dir / "graduation-test.md"
personal_report = paper_dir / "personal-report.md"
session_file = paper_dir / "session.md"
profile_file = study_root / "learner_profile.md"
skeleton_file = paper_dir / "skeleton.md"
placeholder = re.compile(r"\{\{[^{}]+\}\}")

required_paths = [session_file, skeleton_file, personal_report, test_file]
issues: list[str] = []
for path in required_paths:
    text = path.read_text(encoding="utf-8")
    matches = sorted(set(placeholder.findall(text)))
    if matches:
        issues.append(f"{path.name}: unresolved placeholders -> {', '.join(matches[:3])}")

if issues:
    print("graduation blocked:")
    for item in issues:
        print(f"- {item}")
    raise SystemExit(2)

test_text = test_file.read_text(encoding="utf-8")
score_matches = re.findall(r"(?m)^\|\s*(Q\d+)\s*\|\s*([0-9]+(?:\.[0-9]+)?)\s*\|", test_text)
if len(score_matches) != 10:
    raise SystemExit("graduation blocked: all 10 score cells must be filled before finalizing")

scores = [(qid, float(value)) for qid, value in score_matches]
total = sum(score for _, score in scores)
result = "通过" if total >= 8 else "未通过"
weak_questions = [qid for qid, score in scores if score < 1]

def sanitize_cell(value: str, limit: int = 48) -> str:
    cleaned = " ".join(value.replace("|", "/").split())
    if not cleaned:
        return "—"
    if len(cleaned) <= limit:
        return cleaned
    return cleaned[: limit - 1].rstrip() + "…"

def extract_heading_title(text: str) -> str:
    match = re.search(r"(?m)^#\s*结业测试\s*·\s*(.+?)\s*$", text)
    if match:
        return match.group(1).strip()
    return paper_dir.name

def extract_gain(text: str) -> str:
    match = re.search(r"(?ms)^### 实质性认知变化\s*\n\n(.*?)(?=\n---|\n## |\Z)", text)
    if not match:
        return "—"
    value = " ".join(line.strip() for line in match.group(1).splitlines() if line.strip())
    if not value or placeholder.search(value):
        return "—"
    return value

def extract_open_issues(text: str) -> str:
    values = [item.strip() for item in re.findall(r"(?m)^\s*-\s*\[\s\]\s*(.+)$", text)]
    defaults = {
        "输出当前轮最关键的认知问题",
        "写下下一轮要验证的假设",
    }
    values = [item for item in values if item and item not in defaults]
    return "；".join(values[:2]) if values else "—"

paper_name = extract_heading_title(test_text)
gain = extract_gain(personal_report.read_text(encoding="utf-8"))
open_issues = extract_open_issues(session_file.read_text(encoding="utf-8"))
today = datetime.now().strftime("%Y-%m-%d")
score_text = f"{total:g}/10"

result_line = f"**结果：** {result}（{score_text}）"
if result != "通过" and weak_questions:
    result_line += f"，需补强：{', '.join(weak_questions)}"

if re.search(r"(?m)^\*\*结果：\*\*.*$", test_text):
    test_text = re.sub(r"(?m)^\*\*结果：\*\*.*$", result_line, test_text)
else:
    test_text += "\n" + result_line + "\n"
test_text = re.sub(
    r"(?m)^(\|\s*\*\*总分\*\*\s*\|\s*\*\*)([^*]+)(\*\*\s*\|\s*\|)$",
    rf"\g<1>{score_text}\g<3>",
    test_text,
)
test_file.write_text(test_text, encoding="utf-8")

session_text = session_file.read_text(encoding="utf-8")
next_step = "选择下一篇论文或追进延伸建议"
if result != "通过":
    next_step = f"根据 {', '.join(weak_questions) if weak_questions else '结业测试结果'} 开启补强轮次"
session_text = re.sub(r"(?m)^- \*\*下一步\*\*：.*$", f"- **下一步**：{next_step}", session_text)
session_text = re.sub(r"(?m)^- \*\*最后更新\*\*：.*$", f"- **最后更新**：{datetime.now().strftime('%Y-%m-%d %H:%M')}", session_text)
session_file.write_text(session_text, encoding="utf-8")

if result != "通过":
    print(f"graduation finalized: {paper_name} -> {result} ({score_text})")
    if weak_questions:
        print(f"remediation: {', '.join(weak_questions)}")
    raise SystemExit(0)

profile_text = profile_file.read_text(encoding="utf-8")
row = f"| {paper_name} | {today} | {score_text} | {sanitize_cell(gain)} | {sanitize_cell(open_issues)} |"

table_pattern = re.compile(
    r"(?ms)(^## 论文学习记录\s*\n\n\| 论文 \| 完成时间 \| 结业得分 \| 最大收获 \| 遗留问题 \|\n\|[-| ]+\|\n)(.*?)(?=\n---|\n## |\Z)"
)
match = table_pattern.search(profile_text)
if not match:
    raise SystemExit("learner_profile.md missing expected '论文学习记录' table")

body = match.group(2).strip("\n")
rows = [line for line in body.splitlines() if line.strip()]
updated_rows = []
replaced = False
for existing in rows:
    if existing.startswith(f"| {paper_name} |"):
        updated_rows.append(row)
        replaced = True
    else:
        updated_rows.append(existing)
if not replaced:
    updated_rows.append(row)

new_block = match.group(1) + ("\n".join(updated_rows) + "\n" if updated_rows else "")
profile_text = profile_text[: match.start()] + new_block + profile_text[match.end():]
profile_text = re.sub(
    r"(?m)^- \*\*已完成论文数\*\*：.*$",
    f"- **已完成论文数**：{len(updated_rows)}",
    profile_text,
)

growth_entry = f"- {today} · {paper_name}: {sanitize_cell(gain, 72)}"
growth_pattern = re.compile(r"(?ms)(^### 成长轨迹\s*\n)(.*?)(?=\n## |\Z)")
growth_match = growth_pattern.search(profile_text)
if growth_match:
    growth_body = growth_match.group(2).strip("\n")
    growth_lines = [line for line in growth_body.splitlines() if line.strip()]
    growth_lines = [line for line in growth_lines if paper_name not in line]
    growth_lines.append(growth_entry)
    replacement = growth_match.group(1) + ("\n".join(growth_lines) + "\n")
    profile_text = profile_text[: growth_match.start()] + replacement + profile_text[growth_match.end():]

profile_file.write_text(profile_text, encoding="utf-8")

print(f"graduation finalized: {paper_name} -> {result} ({score_text})")
print(f"learner profile updated: {profile_file}")
PY
}

cmd_status() {
  local paper_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --paper-dir) paper_dir="${2:-}"; shift 2 ;;
      *) die "unknown status argument: $1" ;;
    esac
  done

  [[ -n "$paper_dir" ]] || die "status requires --paper-dir"
  paper_dir="$(abs_path "$paper_dir")"
  local session_file="${paper_dir}/session.md"
  [[ -f "$session_file" ]] || die "session file not found: $session_file"

  local study_root
  study_root="$(resolve_study_root_from_paper_dir "$paper_dir")"

  echo "paper_dir: $paper_dir"
  session_summary "$session_file"

  local placeholder_output
  placeholder_output="$(paper_placeholder_report "$paper_dir")"
  if [[ -n "$placeholder_output" ]]; then
    echo "placeholders:"
    printf "%s\n" "$placeholder_output"
  else
    echo "placeholders: none in tracked study docs"
  fi

  if git -C "$study_root" rev-parse --show-toplevel >/dev/null 2>&1; then
    echo "git:"
    echo "  root: $(git -C "$study_root" rev-parse --show-toplevel)"
    local git_output
    git_output="$(git -C "$study_root" status --short -- . || true)"
    if [[ -n "$git_output" ]]; then
      printf "%s\n" "$git_output" | sed 's/^/  /'
    else
      echo "  clean"
    fi
  else
    echo "git: not initialized"
  fi
}

cmd_profile() {
  local study_root=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --study-root) study_root="${2:-}"; shift 2 ;;
      *) die "unknown profile argument: $1" ;;
    esac
  done

  [[ -n "$study_root" ]] || die "profile requires --study-root"
  study_root="$(abs_path "$study_root")"
  local profile_file="${study_root}/learner_profile.md"
  [[ -f "$profile_file" ]] || die "learner profile not found: $profile_file"

  echo "profile: $profile_file"
  cat "$profile_file"
}

cmd_commit() {
  local repo_root=""
  local paper_dir=""
  local paper=""
  local round=""
  local gain=""
  local finding=""
  local status_text=""
  local next_text=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo-root) repo_root="${2:-}"; shift 2 ;;
      --paper-dir) paper_dir="${2:-}"; shift 2 ;;
      --paper) paper="${2:-}"; shift 2 ;;
      --round) round="${2:-}"; shift 2 ;;
      --gain) gain="${2:-}"; shift 2 ;;
      --finding) finding="${2:-}"; shift 2 ;;
      --status) status_text="${2:-}"; shift 2 ;;
      --next) next_text="${2:-}"; shift 2 ;;
      *) die "unknown commit argument: $1" ;;
    esac
  done

  [[ -n "$paper" && -n "$round" && -n "$gain" && -n "$finding" && -n "$status_text" && -n "$next_text" ]] \
    || die "commit requires --paper --round --gain --finding --status --next"

  if [[ -z "$repo_root" ]]; then
    [[ -n "$paper_dir" ]] || die "commit requires --repo-root or --paper-dir"
    local study_root
    study_root="$(resolve_study_root_from_paper_dir "$paper_dir")"
    repo_root="$(git -C "$study_root" rev-parse --show-toplevel 2>/dev/null || true)"
    [[ -n "$repo_root" ]] || die "no git workspace found for paper dir: $paper_dir"
  else
    repo_root="$(abs_path "$repo_root")"
  fi

  git -C "$repo_root" add -A
  git -C "$repo_root" commit -m "[$paper] Round $round complete

收获：$gain
发现：$finding
状态：$status_text | 下一步：$next_text"
}

subcommand="${1:-help}"
if [[ $# -gt 0 ]]; then
  shift
fi

case "$subcommand" in
  init) cmd_init "$@" ;;
  new-round|next) cmd_new_round "$@" ;;
  validate) cmd_validate "$@" ;;
  graduate) cmd_graduate "$@" ;;
  status|resume) cmd_status "$@" ;;
  profile) cmd_profile "$@" ;;
  commit) cmd_commit "$@" ;;
  help|-h|--help) usage ;;
  *)
    usage >&2
    die "unknown subcommand: $subcommand"
    ;;
esac
