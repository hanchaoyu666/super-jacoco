# Super JaCoCo 落地剧本 (Playbook)

本文件聚焦“可直接复制执行”的场景脚本。若需概念说明参见 usage-guide.md。

## 1. 环境准备

```
# 安装 CLI (示例，按实际替换)
curl -L -o /usr/local/bin/super-jacoco https://your.registry/super-jacoco
chmod +x /usr/local/bin/super-jacoco

# 拉取 jacoco agent
mkdir -p tools/jacoco
curl -L -o tools/jacoco/jacocoagent.jar https://repo1.maven.org/maven2/org/jacoco/org.jacoco.agent/0.8.11/org.jacoco.agent-0.8.11-runtime.jar
```

## 2. 单模块（Maven）本地

```
mvn clean test -DargLine="-javaagent:$(pwd)/tools/jacoco/jacocoagent.jar=destfile=target/jacoco.exec,append=true"
super-jacoco report \
  --exec target/jacoco.exec \
  --classes target/classes \
  --sources src/main/java \
  --html target/coverage/html \
  --xml target/coverage/coverage.xml
```

验证:
- test $? = 0
- target/coverage/html/index.html 存在
- coverage.xml 行覆盖数非 0

## 3. 多模块聚合

```
modules=(module-a module-b module-c)
for m in "${modules[@]}"; do
  (cd $m && mvn -q test -DargLine="-javaagent:$(pwd)/../tools/jacoco/jacocoagent.jar=destfile=target/jacoco.exec,append=true")
done

exec_inputs=$(printf "%s/target/jacoco.exec," "${modules[@]}")
exec_inputs=${exec_inputs%,}

super-jacoco merge --inputs "$exec_inputs" --out coverage/merged/merged.exec

class_paths=$(printf "%s/target/classes:" "${modules[@]}")
class_paths=${class_paths%:}
src_paths=$(printf "%s/src/main/java:" "${modules[@]}")
src_paths=${src_paths%:}

super-jacoco report \
  --exec coverage/merged/merged.exec \
  --classes "$class_paths" \
  --sources "$src_paths" \
  --html coverage/report/html \
  --xml coverage/report/coverage.xml
```

## 4. Diff 覆盖 + Gate (PR 场景)

```
git fetch origin main:refs/remotes/origin/main
super-jacoco diff \
  --exec coverage/merged/merged.exec \
  --classes "$class_paths" \
  --sources "$src_paths" \
  --git-base origin/main \
  --html coverage/report/diff-html \
  --xml coverage/report/diff.xml

super-jacoco gate \
  --exec coverage/merged/merged.exec \
  --rule "diff.line>=0.80" \
  --rule "overall.line>=0.50"
```

## 5. 生成基线（主干定期）

```
super-jacoco baseline create \
  --exec coverage/merged/merged.exec \
  --classes "$class_paths" \
  --sources "$src_paths" \
  --out baseline/baseline.json
```

## 6. Docker Compose 多服务

docker-compose.yml 关键片段:
```yaml
services:
  svc-a:
    image: your/app-a
    environment:
      - JAVA_TOOL_OPTIONS=-javaagent:/jacoco/jacocoagent.jar=destfile=/coverage/a.exec,append=true
    volumes: [ "coverage:/coverage" ]
  svc-b:
    image: your/app-b
    environment:
      - JAVA_TOOL_OPTIONS=-javaagent:/jacoco/jacocoagent.jar=destfile=/coverage/b.exec,append=true
    volumes: [ "coverage:/coverage" ]
  merge:
    image: super-jacoco:latest
    command: >
      merge --inputs /coverage/a.exec,/coverage/b.exec --out /coverage/merged.exec
    volumes: [ "coverage:/coverage" ]
volumes:
  coverage: {}
```

运行:
```
docker compose up -d
# 触发请求 / 测试流量
docker compose run --rm merge
```

## 7. Kubernetes 快速采集 (单 Deployment)

1) Pod 注入:
```
env:
- name: JAVA_TOOL_OPTIONS
  value: "-javaagent:/jacoco/jacocoagent.jar=destfile=/coverage/exec-$(POD_NAME).exec,append=true,includes=com.example.*"
```
2) 通过 Sidecar 合并:
```
super-jacoco merge --inputs /coverage --pattern "*.exec" --out /coverage/merged.exec
```
3) Job 生成报告并上传（自定义上传逻辑）。

## 8. Git Hook (pre-push)

```
git config core.hooksPath .githooks
# 编辑 .githooks/pre-push (已提供)
chmod +x .githooks/pre-push
```

测试:
```
git push
# 若 diff.line < 阈值，push 被拒绝
```

## 9. 常用排除策略模板

```
--exclusions '**/config/**,**/dto/**,**/*Application.class,**/generated/**'
```

## 10. 退出码语义 (CLI 约定)

| 动作 | 成功码 | 失败码 |
| ---- | ------ | ------ |
| merge/report/diff | 0 | >0=参数或文件错误 |
| gate | 0 | 2=未达标 其它=运行错误 |
| baseline create/diff | 0 | >0=文件/解析错误 |

在 CI 中直接 `set -e` 即可。

## 11. 快速验证脚本

```
test -f coverage/report/html/index.html || { echo "缺少 HTML"; exit 10; }
grep -q '<counter type="LINE"' coverage/report/coverage.xml || { echo "XML 无行计数"; exit 11; }
```

## 12. 渐进式引入建议

阶段:
1) 本地脚本 → 报告可视化
2) CI 报告归档
3) Diff + Gate（低阈值）
4) 引入 Baseline
5) 容器 / K8s 扩展
6) 阈值提升 + 指标追踪

完成某阶段后记录到质量看板。

结束。
