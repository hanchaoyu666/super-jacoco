#!/usr/bin/env bash
set -euo pipefail

# 多模块聚合脚本
# 使用: ./scripts/coverage-merge.sh module-a module-b ...
# 若未传参数则自动发现含 pom.xml 的子目录

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODULES=("$@")

if [ ${#MODULES[@]} -eq 0 ]; then
  mapfile -t MODULES < <(find "${ROOT_DIR}" -maxdepth 1 -type d -not -path '*/.*' -not -path "${ROOT_DIR}" -exec test -f "{}/pom.xml" \; -print | xargs -I{} basename "{}")
fi

echo "[INFO] 模块: ${MODULES[*]}"

AGENT_JAR="${ROOT_DIR}/tools/jacoco/jacocoagent.jar"
if [ ! -f "${AGENT_JAR}" ]; then
  mkdir -p "$(dirname "${AGENT_JAR}")"
  curl -sSL -o "${AGENT_JAR}" https://repo1.maven.org/maven2/org/jacoco/org.jacoco.agent/0.8.11/org.jacoco.agent-0.8.11-runtime.jar
fi

EXEC_LIST=()
CLASS_PATHS=()
SRC_PATHS=()

for m in "${MODULES[@]}"; do
  echo "[STEP] ${m} 测试"
  (cd "${ROOT_DIR}/${m}" && mvn -q test -DargLine="-javaagent:${AGENT_JAR}=destfile=target/jacoco.exec,append=true")
  EXEC_LIST+=("${ROOT_DIR}/${m}/target/jacoco.exec")
  CLASS_PATHS+=("${ROOT_DIR}/${m}/target/classes")
  SRC_PATHS+=("${ROOT_DIR}/${m}/src/main/java")
done

MERGE_DIR="${ROOT_DIR}/coverage/merged"
REPORT_DIR="${ROOT_DIR}/coverage/report"
mkdir -p "${MERGE_DIR}" "${REPORT_DIR}"

echo "[STEP] 合并 exec"
super-jacoco merge --inputs "$(IFS=,; echo "${EXEC_LIST[*]}")" --out "${MERGE_DIR}/merged.exec"

echo "[STEP] 生成聚合报告"
super-jacoco report \
  --exec "${MERGE_DIR}/merged.exec" \
  --classes "$(IFS=:; echo "${CLASS_PATHS[*]}")" \
  --sources "$(IFS=:; echo "${SRC_PATHS[*]}")" \
  --html "${REPORT_DIR}/html" \
  --xml "${REPORT_DIR}/coverage.xml"

echo "[OK] 报告路径: ${REPORT_DIR}/html/index.html"
