#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL_MAKER_CMD="${ROOT_DIR}/../../bagakit-skill-maker/scripts/bagakit-skill-maker.sh"

if [[ -x "${SKILL_MAKER_CMD}" ]]; then
  sh "${SKILL_MAKER_CMD}" runtime-gate --skill-dir "${ROOT_DIR}" >/dev/null
fi

required=(
  "${ROOT_DIR}/SKILL.md"
  "${ROOT_DIR}/SKILL_PAYLOAD.json"
  "${ROOT_DIR}/README.md"
  "${ROOT_DIR}/Makefile"
  "${ROOT_DIR}/agents/openai.yaml"
  "${ROOT_DIR}/templates/session.md.tpl"
  "${ROOT_DIR}/templates/skeleton.md.tpl"
  "${ROOT_DIR}/templates/personal-report.md.tpl"
  "${ROOT_DIR}/templates/raw-transcript.md.tpl"
  "${ROOT_DIR}/templates/graduation-test.md.tpl"
  "${ROOT_DIR}/templates/learner_profile.md.tpl"
  "${ROOT_DIR}/scripts/bagakit-scripts.sh"
  "${ROOT_DIR}/scripts/init-paper.sh"
  "${ROOT_DIR}/scripts/new-round.sh"
  "${ROOT_DIR}/scripts/validate-structure.sh"
  "${ROOT_DIR}/scripts/graduation-test.sh"
)

for file in "${required[@]}"; do
  if [[ ! -f "${file}" ]]; then
    echo "error: missing required file: ${file}" >&2
    exit 1
  fi
done

for script in "${ROOT_DIR}"/scripts/*.sh; do
  bash -n "${script}"
done

tmp_root="$(mktemp -d -t bagakit-paper-learn.XXXXXX)"
trap 'rm -rf "${tmp_root}"' EXIT

bash "${ROOT_DIR}/scripts/init-paper.sh" \
  --study-root "${tmp_root}/study" \
  --domain systems \
  --direction memory \
  --paper "Test Paper" >/dev/null

git -C "${tmp_root}/study" rev-parse --show-toplevel >/dev/null

bash "${ROOT_DIR}/scripts/validate-structure.sh" \
  --study-root "${tmp_root}/study" \
  --paper-dir "${tmp_root}/study/systems/memory/test-paper" >/dev/null

bash "${ROOT_DIR}/scripts/new-round.sh" \
  --paper-dir "${tmp_root}/study/systems/memory/test-paper" \
  --current-round 1 >/dev/null

python3 - "${tmp_root}/study/systems/memory/test-paper" <<'PY'
import re
import sys
from pathlib import Path

paper_dir = Path(sys.argv[1])

personal = paper_dir / "personal-report.md"
text = personal.read_text(encoding="utf-8")
text = text.replace("{{这篇论文之后，我的认知发生了什么变化？用具体的语言描述}}", "我开始能把机制边界和实验设计联系起来，而不是只复述摘要。")
text = text.replace("{{知识点1}}", "记忆策略")
text = text.replace("{{知识点2}}", "实验边界")
text = text.replace("{{知识点}}", "检索记忆")
text = text.replace("{{表现描述}}", "能解释失败场景")
text = text.replace("{{为什么}}", "追问后能给出边界条件")
text = text.replace("{{建议}}", "把该机制和自己的系统设计做一次映射")
text = re.sub(r"\{\{[^{}]+\}\}", "已补充", text)
personal.write_text(text, encoding="utf-8")

session = paper_dir / "session.md"
session_text = session.read_text(encoding="utf-8")
session_text = session_text.replace("输出当前轮最关键的认知问题", "还需要把实验设置和真实部署场景对齐")
session_text = session_text.replace("写下下一轮要验证的假设", "验证该机制在长时任务中的退化边界")
session.write_text(session_text, encoding="utf-8")

skeleton = paper_dir / "skeleton.md"
skeleton_text = skeleton.read_text(encoding="utf-8")
skeleton_text = re.sub(r"\{\{[^{}]+\}\}", "已补充", skeleton_text)
skeleton.write_text(skeleton_text, encoding="utf-8")

test = paper_dir / "graduation-test.md"
test_text = test.read_text(encoding="utf-8")
replacements = {
    "{{针对核心机制的边界条件提问}}": "什么时候该机制会因错误记忆污染而失效？",
    "{{第二个边界条件问题}}": "如果输入分布变化，门控还稳定吗？",
    "{{对比类问题，要求说到设计哲学层面}}": "它和纯检索增强方案的本质差异是什么？",
    "{{第二个对比问题}}": "它和静态摘要记忆的设计哲学差异是什么？",
    "{{针对实验设计提问}}": "实验是否覆盖长期任务漂移？",
    "{{第二个实验设计问题}}": "基线是否足够公平？",
    "{{要求提出具体技术方案}}": "如果你要加冲突检测，会怎么做？",
    "{{第二个改进问题}}": "如果你要压缩成本，会怎么改？",
    "{{结合学习者背景的启发类问题}}": "它对你的 memory harness 有什么启发？",
    "{{第二个启发类问题}}": "它能变成什么研究问题？",
    "{{通过 / 未通过，需补强：[薄弱点列表]}}": "待评分",
}
for src, dst in replacements.items():
    test_text = test_text.replace(src, dst)

scores = {
    "Q1": "1",
    "Q2": "1",
    "Q3": "1",
    "Q4": "1",
    "Q5": "0.5",
    "Q6": "1",
    "Q7": "1",
    "Q8": "1",
    "Q9": "1",
    "Q10": "1",
}
for qid, score in scores.items():
    test_text = re.sub(
        rf"(?m)^(\|\s*{qid}\s*\|\s*)\|",
        rf"\g<1>{score} |",
        test_text,
    )
test.write_text(test_text, encoding="utf-8")
PY

bash "${ROOT_DIR}/scripts/graduation-test.sh" \
  --paper-dir "${tmp_root}/study/systems/memory/test-paper" >/dev/null

grep -q "Test Paper" "${tmp_root}/study/learner_profile.md"
grep -q "1" "${tmp_root}/study/learner_profile.md"
grep -q "9.5/10" "${tmp_root}/study/systems/memory/test-paper/graduation-test.md"

echo "ok: skill validation passed"
