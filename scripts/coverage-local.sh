#!/usr/bin/env bash
set -euo pipefail

# 单模块 / 当前模块本地覆盖运行脚本
# 使用: ./scripts/coverage-local.sh
# 依赖: mvn, super-jacoco, jacocoagent.jar

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENT_JAR="${ROOT_DIR}/tools/jacoco/jacocoagent.jar"
EXEC_FILE="target/jacoco.exec"
HTML_DIR="target/coverage/html"
XML_FILE="target/coverage/coverage.xml"

if [ ! -f "${AGENT_JAR}" ]; then
  echo "[INFO] 下载 jacoco agent"
  mkdir -p "$(dirname "${AGENT_JAR}")"
  curl -sSL -o "${AGENT_JAR}" https://repo1.maven.org/maven2/org/jacoco/org.jacoco.agent/0.8.11/org.jacoco.agent-0.8.11-runtime.jar
fi

echo "[STEP] 执行测试并采集覆盖"
mvn -q clean test -DargLine="-javaagent:${AGENT_JAR}=destfile=${EXEC_FILE},append=true"

test -s "${EXEC_FILE}" || { echo "[ERR] 未生成 exec: ${EXEC_FILE}"; exit 1; }

echo "[STEP] 生成报告"
super-jacoco report \
  --exec "${EXEC_FILE}" \
  --classes target/classes \
  --sources src/main/java \
  --html "${HTML_DIR}" \
  --xml "${XML_FILE}"

echo "[OK] 报告生成: ${HTML_DIR}/index.html"
