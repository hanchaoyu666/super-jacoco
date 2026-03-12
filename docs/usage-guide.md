# Super JaCoCo 使用指南

> 目标：让团队在本地、CI、Docker、Kubernetes 环境中统一、可重复地收集、合并与发布代码覆盖率（含差异覆盖与质量门控）。

---

## 1. 为什么要用（价值与适用场景）

- 多模块 / Monorepo：统一聚合覆盖率报告，避免各自孤岛。
- 增量/差异覆盖（Diff Coverage）：评审 Pull Request 时只关注新增或修改代码的测试质量。
- 质量门（Quality Gate）：在 PR / Pipeline 阶段自动阻断低覆盖变更。
- 历史基线（Baseline）：构建“遗留存量”与“新增增量”分离策略，聚焦持续改善。
- 环境统一：本地 / CI / Docker / Kubernetes 流程一致，降低维护成本。

---

## 2. 核心概念速览

| 概念 | 中文术语 | 说明 |
| ---- | -------- | ---- |
| Instrumentation | 插桩 | 通过修改字节码插入计数指令；可运行时(on-the-fly)或编译后(offline)。 |
| Exec Data (jacoco.exec) | 覆盖数据文件 | JVM 运行带 Agent 后生成的二进制执行轨迹，可多次/多处合并。 |
| Session | 会话 | 一次 JVM 生命期或测试阶段的覆盖数据范围。 |
| Bundle / Module | 统计单元 | 报表中展示的逻辑模块（子工程、分层聚合）。 |
| Metrics | 度量指标 | 指令(instruction)、分支(branch)、行(line)、方法(method)、类(class)、复杂度(complexity)。 |
| Merge (Aggregation) | 合并 | 将多个 exec 数据整合为一个 merged.exec。 |
| Baseline | 基线 | 选定历史点（通常 main 稳定时）的覆盖基准，用于区分“存量 vs 增量”。 |
| Diff Coverage | 差异覆盖率 | 仅统计变更文件/变更行的覆盖情况（关注新增质量）。 |
| Quality Gate | 质量门 | 设定阈值（例：diff 行覆盖≥80%），失败即阻断流水线 / PR。 |
| Exclusions | 排除规则 | 过滤无需统计的类（配置、DTO、生成代码）。 |
| Report Types | 报表类型 | HTML 可视化，XML 机器可读（供 Sonar/平台接入），CSV/JSON 做二次分析。 |
| Offline vs On-the-fly | 离线 vs 在线插桩 | 离线=构建阶段增强；在线=JVM 启动加载 Agent（更常见）。 |
| Agent | 代理 | 以 -javaagent 形式注入的字节码增强与采集组件。 |
| Includes | 包含过滤 | 仅对匹配模式的类插桩，可减少性能开销。 |
| Append | 追加 | destfile 已存在时是否追加；多阶段测试需开启 append=true。 |
| SessionId | 会话标识 | 防止多个实例写同一文件冲突，可在参数中指定。 |
| Line vs Instruction | 行 vs 指令覆盖 | 行覆盖粗粒度，指令覆盖更精细（行内多分支时差异更明显）。 |
| Branch Coverage | 分支覆盖 | if/switch 等决策点是否两侧/多路均被执行。 |

---

## 3. 整体工作流程

1. 准备阶段  
   - 选择在线或离线模式，配置排除规则与输出目录。
2. 启动与执行  
   - 运行测试（单测 / 集成测 / 端到端），生成多个 *.exec。
3. 收集与归档  
   - 将分布式 / 多容器 / 多模块的 exec 拉取到统一工作目录。
4. 合并（Merge）  
   - 输出 merged.exec。
5. 生成报告（Report）  
   - 基于 class/output + sources + merged.exec 产出 HTML / XML。
6. 差异分析（Diff）  
   - 对比分支与基线（如 main 分支）或 Git 提交范围。
7. 质量门评估（Gate）  
   - 若达标 => 继续；否则 => Pipeline 失败 / PR 阻断。
8. 发布与存档  
   - 报告归档（CI Artifact）、推送到内网站点、存 S3 / OSS。
9. 长期基线更新（可选）  
   - 重要里程碑或主干质量显著提升时更新 baseline。

### 3.1 可视化流程图（快速理解）
```mermaid
flowchart LR
  A[准备配置\n选择模式/排除规则] --> B[执行测试/运行服务\n生成多份 *.exec]
  B --> C[收集归档\n集中到 coverage/raw]
  C --> D[合并 Merge\n输出 merged.exec]
  D --> E[生成报告\nHTML/XML/差异报告]
  E --> F[差异分析 Diff\n对比 Git 基线或 baseline.json]
  F --> G[质量门 Gate\n阈值校验 通过/失败]
  G --> H{是否达标?}
  H -->|是| I[发布/归档 Artifact\n上传存储/门户]
  H -->|否| J[阻断流水线\n反馈开发修复]
  I --> K[（可选）更新基线\n质量提升后刷新 baseline]
```

若渲染不支持 Mermaid，可参考 ASCII 版本：

```
[准备配置]
     |
     v
[执行测试/运行服务] --> 产出多份 *.exec
     |
     v
[收集归档] --> coverage/raw/*.exec
     |
     v
[合并 merged.exec]
     |
     v
[生成报告 HTML / XML / Diff]
     |
     v
[质量门 Gate 检查]
   /    \
  通过  失败
  |       \
[发布]   [阻断 + 反馈]
  |
  v
(可选 更新基线)
```

### 3.2 步骤要点（中文强化说明）
1. 准备：定义 includes/exclusions；决定在线 Agent（推荐）还是离线；规划输出目录（如 coverage/raw, coverage/merged）。  
2. 执行：单测 / 集成 / 端到端测试阶段均可产生 exec（append=true）。  
3. 收集：多模块、多容器通过复制、挂载卷、制品下载等方式集中。  
4. 合并：确保类版本一致（避免不同时间重新编译导致行号漂移）。  
5. 报告：提供 HTML 可读性 + XML 供质量平台；必要时生成差异报告。  
6. 差异分析：基于 Git diff 或 baseline；仅统计增量文件行。  
7. 质量门：设置逐步提升的阈值，先控制 diff 覆盖，再逐步关注 overall。  
8. 发布：Artifact / 对象存储 / 内部门户；便于回溯与趋势分析。  
9. 更新基线：仅在质量显著提升且希望“锁定现状”作为新参照时执行。  

---

## 4. 快速开始（最短路径示例）

假设：Maven 项目 + 在线 Agent + 单模块。

(1) 启动测试（附加 Agent）:
```
mvn -DargLine="-javaagent:/path/to/jacocoagent.jar=destfile=target/jacoco.exec,append=true,includes=*" test
```

(2) 生成报告（使用 super-jacoco CLI 假设）:
```
super-jacoco report \
  --exec target/jacoco.exec \
  --classes target/classes \
  --sources src/main/java \
  --html target/jacoco-html \
  --xml target/jacoco.xml
```

(3) 浏览 HTML: 打开 target/jacoco-html/index.html。

---

## 4.1 五分钟极简落地（Copy & Paste）

目标：单模块 Maven 工程，生成覆盖 + Diff Gate。

步骤:
1) 取得 jacocoagent.jar（示例放在 tools/jacoco/ 目录）
```
mkdir -p tools/jacoco
curl -L -o tools/jacoco/jacocoagent.jar https://repo1.maven.org/maven2/org/jacoco/org.jacoco.agent/0.8.11/org.jacoco.agent-0.8.11-runtime.jar
```

2) 运行测试并生成 exec
```
mvn clean test -DargLine="-javaagent:$(pwd)/tools/jacoco/jacocoagent.jar=destfile=target/jacoco.exec,append=true"
test -f target/jacoco.exec && echo "[OK] exec 生成成功" || echo "[ERR] 未生成 exec"
```

3) 生成报告
```
super-jacoco report \
  --exec target/jacoco.exec \
  --classes target/classes \
  --sources src/main/java \
  --html target/coverage/html \
  --xml target/coverage/coverage.xml
echo "打开: target/coverage/html/index.html"
```

4) 计算 diff 覆盖率（相对 main）
```
git fetch origin main:refs/remotes/origin/main
super-jacoco diff \
  --exec target/jacoco.exec \
  --classes target/classes \
  --sources src/main/java \
  --git-base origin/main \
  --html target/coverage/diff-html \
  --xml target/coverage/diff.xml
```

5) Gate（新增行覆盖≥80%）
```
super-jacoco gate --exec target/jacoco.exec --rule "diff.line>=0.80"
echo "退出码 $?: 0=通过 其它=失败"
```

6) 常见验证
- target/jacoco.exec 大小 > 0
- HTML 报告包含至少一个包
- diff-html 中出现本次修改的类
- Gate 失败时在 CI 中使任务红灯

快速问题排查:
- 0 字节 exec：确认 -javaagent 路径是否绝对路径
- class 未显示：确认使用编译后 classes 而非源码路径
- diff 为空：确认已修改文件且 fetch-depth=0

---

## 5. 多模块聚合（示例）

结构:
```
root
 ├─ module-a
 ├─ module-b
 └─ module-c
```

各模块运行测试产生：
```
module-a/target/jacoco.exec
module-b/target/jacoco.exec
module-c/target/jacoco.exec
```

合并:
```
super-jacoco merge \
  --inputs module-a/target/jacoco.exec,module-b/target/jacoco.exec,module-c/target/jacoco.exec \
  --out target/merged.exec
```

生成聚合报告（多 sources / 多 classes）:
```
super-jacoco report \
  --exec target/merged.exec \
  --classes module-a/target/classes:module-b/target/classes:module-c/target/classes \
  --sources module-a/src/main/java:module-b/src/main/java:module-c/src/main/java \
  --html target/site/coverage-html \
  --xml target/site/coverage.xml
```

---

## 6. Gradle 示例

build.gradle.kts 片段（利用 JaCoCo 插件）:
```kotlin
plugins {
  jacoco
}

tasks.test {
  useJUnitPlatform()
  finalizedBy(tasks.jacocoTestReport)
}

jacoco {
  toolVersion = "0.8.11"
}

tasks.jacocoTestReport {
  reports {
    xml.required.set(true)
    html.required.set(true)
  }
}
```

再利用 super-jacoco 进行多模块合并与 diff 分析（逻辑与 Maven 同）。

---

## 7. 差异覆盖 (Diff Coverage)

典型命令（假设支持 git diff 输入）:
```
# 计算当前分支相对 origin/main 的差异覆盖
super-jacoco diff \
  --exec target/merged.exec \
  --classes target/classes \
  --sources src/main/java \
  --git-base origin/main \
  --xml target/diff-coverage.xml \
  --html target/diff-coverage-html
```

若需自定义 diff 文件列表：
```
git diff --name-only origin/main...HEAD > changed.txt
super-jacoco diff \
  --exec target/merged.exec \
  --file-list changed.txt \
  --classes target/classes \
  --sources src/main/java
```

---

## 8. 基线 (Baseline) 与质量门 (Quality Gate)

(1) 生成基线（在 main 分支稳定时）:
```
super-jacoco baseline create \
  --exec target/merged.exec \
  --classes target/classes \
  --sources src/main/java \
  --out baseline.json
```

(2) 使用基线计算增量:
```
super-jacoco baseline diff \
  --baseline baseline.json \
  --exec target/merged.exec \
  --out baseline-delta.json
```

(3) 质量门（示例：新增行覆盖 ≥ 80%，整体分支覆盖 ≥ 60%）:
```
super-jacoco gate \
  --exec target/merged.exec \
  --diff baseline.json \
  --rule "diff.line>=0.80" \
  --rule "overall.branch>=0.60"
```
退出码非 0 即失败，可直接用于 CI 阶段。

---

## 9. 排除与过滤 (Exclusions)

配置策略（示例 YAML）:
```yaml
exclusions:
  - "**/config/**"
  - "**/dto/**"
  - "**/generated/**"
  - "**/*Application.class"
includes:
  - "com/example/**"
```

命令使用:
```
super-jacoco report \
  --exec target/merged.exec \
  --classes target/classes \
  --sources src/main/java \
  --exclusions '**/config/**,**/dto/**' \
  --html target/jacoco-html
```

---

## 10. 配置文件（示例 super-jacoco.yml）

```yaml
exec:
  inputs:
    - module-a/target/jacoco.exec
    - module-b/target/jacoco.exec
  merged: target/coverage/merged.exec

report:
  classes:
    - module-a/target/classes
    - module-b/target/classes
  sources:
    - module-a/src/main/java
    - module-b/src/main/java
  output:
    html: target/coverage/html
    xml: target/coverage/coverage.xml
  exclusions:
    - "**/generated/**"

diff:
  gitBase: origin/main

gate:
  rules:
    - metric: diff.line
      op: ">="
      value: 0.80
    - metric: overall.branch
      op: ">="
      value: 0.60
```

一键执行:
```
super-jacoco run --config super-jacoco.yml
```

---

## 11. 在 CI 中（GitHub Actions 示例）

.github/workflows/coverage.yml:
```yaml
name: Coverage

on:
  pull_request:
  push:
    branches: [ main ]

jobs:
  coverage:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - name: Setup JDK
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: 21
      - name: Build & Test
        run: |
          mvn -DargLine="-javaagent:./jacocoagent.jar=destfile=target/jacoco.exec,append=true" -B test
      - name: Merge & Report
        run: |
          super-jacoco merge --inputs target/jacoco.exec --out target/merged.exec
          super-jacoco report --exec target/merged.exec --classes target/classes --sources src/main/java --xml target/jacoco.xml --html target/jacoco-html
      - name: Diff Coverage
        if: github.event_name == 'pull_request'
        run: |
          super-jacoco diff --exec target/merged.exec --classes target/classes --sources src/main/java --git-base origin/main --html target/diff-html --xml target/diff.xml
      - name: Quality Gate
        if: github.event_name == 'pull_request'
        run: |
          super-jacoco gate --exec target/merged.exec --rule "diff.line>=0.80"
      - name: Archive
        uses: actions/upload-artifact@v4
        with:
          name: coverage-report
          path: |
            target/jacoco-html
            target/diff-html
            target/jacoco.xml
```

---

## 12. Jenkins Pipeline 示例

```groovy
pipeline {
  agent any
  stages {
    stage('Checkout') {
      steps { checkout scm }
    }
    stage('Build & Test') {
      steps {
        sh 'mvn -DargLine="-javaagent:${WORKSPACE}/jacocoagent.jar=destfile=target/jacoco.exec,append=true" -B test'
      }
    }
    stage('Coverage Merge & Report') {
      steps {
        sh '''
          super-jacoco merge --inputs target/jacoco.exec --out target/merged.exec
          super-jacoco report --exec target/merged.exec --classes target/classes --sources src/main/java --xml target/jacoco.xml --html target/jacoco-html
        '''
      }
    }
    stage('Diff & Gate') {
      when { changeRequest() }
      steps {
        sh '''
          git fetch origin main:refs/remotes/origin/main
          super-jacoco diff --exec target/merged.exec --classes target/classes --sources src/main/java --git-base origin/main --xml target/diff.xml
          super-jacoco gate --exec target/merged.exec --rule "diff.line>=0.80"
        '''
      }
    }
  }
  post {
    always {
      archiveArtifacts artifacts: 'target/jacoco-html/**', fingerprint: true
      junit 'target/surefire-reports/*.xml'
    }
  }
}
```

---

## 13. Docker 集成

(1) 典型 Dockerfile（多阶段）

```Dockerfile
# ===== build stage =====
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY . .
# 运行测试并生成 jacoco.exec
RUN mvn -DskipTests=false -DargLine="-javaagent:/jacoco/jacocoagent.jar=destfile=target/jacoco.exec,append=true" test

# ===== runtime stage =====
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/app.jar app.jar
# 可选：拷贝覆盖文件以在容器外聚合
COPY --from=build /app/target/jacoco.exec /coverage/jacoco.exec
ENTRYPOINT ["java","-jar","app.jar"]
```

(2) 单独覆盖收集容器（若使用 super-jacoco CLI）:
```
docker run --rm \
  -v $(pwd)/coverage:/coverage \
  super-jacoco:latest \
  merge --inputs /coverage/*.exec --out /coverage/merged.exec
```

(3) docker-compose 聚合示例（多服务写入共享卷）:
```yaml
version: '3.9'
services:
  svc-a:
    image: your/app-a:latest
    volumes:
      - coverage-data:/coverage
    environment:
      - JAVA_TOOL_OPTIONS=-javaagent:/jacoco/jacocoagent.jar=destfile=/coverage/a.exec,append=true
  svc-b:
    image: your/app-b:latest
    volumes:
      - coverage-data:/coverage
    environment:
      - JAVA_TOOL_OPTIONS=-javaagent:/jacoco/jacocoagent.jar=destfile=/coverage/b.exec,append=true
  coverage-merge:
    image: super-jacoco:latest
    depends_on: [svc-a, svc-b]
    command: >
      merge --inputs /coverage/a.exec,/coverage/b.exec --out /coverage/merged.exec
    volumes:
      - coverage-data:/coverage
volumes:
  coverage-data:
```

---

## 14. Kubernetes 部署

(1) 关键思路  
- 使用共享 Volume (emptyDir / PVC) 存放 exec 数据。  
- 每个 Pod 的 JVM 注入 Agent，destfile 指向共享路径唯一文件或使用 sessionId（避免覆盖）。  
- 统一 Job / Sidecar 合并并生成报告（可再上传对象存储）。

(2) Deployment 片段（单服务收集）:
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo-svc
spec:
  replicas: 2
  selector:
    matchLabels:
      app: demo-svc
  template:
    metadata:
      labels:
        app: demo-svc
    spec:
      volumes:
        - name: coverage-data
          emptyDir: {}
        - name: jacoco-agent
          configMap:
            name: jacoco-agent-cm
      containers:
        - name: app
          image: your/imagename:latest
          env:
            - name: JAVA_TOOL_OPTIONS
              value: "-javaagent:/jacoco/jacocoagent.jar=destfile=/coverage/exec-$(POD_NAME).exec,append=true"
            - name: POD_NAME
              valueFrom:
                fieldRef:
                  fieldPath: metadata.name
          volumeMounts:
            - name: coverage-data
              mountPath: /coverage
            - name: jacoco-agent
              mountPath: /jacoco
        - name: coverage-sidecar
          image: super-jacoco:latest
          args:
            - "merge"
            - "--inputs"
            - "/coverage"
            - "--pattern"
            - "*.exec"
            - "--out"
            - "/coverage/merged.exec"
          volumeMounts:
            - name: coverage-data
              mountPath: /coverage
```

(3) ConfigMap（提供 jacocoagent.jar，可替换为 initContainer 下载）:
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: jacoco-agent-cm
binaryData:
  jacocoagent.jar: <Base64>
```

(4) 离线导出报告（Job）:
```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: coverage-report
spec:
  template:
    spec:
      restartPolicy: Never
      volumes:
        - name: coverage-data
          persistentVolumeClaim:
            claimName: coverage-pvc
      containers:
        - name: reporter
          image: super-jacoco:latest
          args:
            - "report"
            - "--exec"
            - "/coverage/merged.exec"
            - "--classes"
            - "/classes"
            - "--sources"
            - "/sources"
            - "--html"
            - "/coverage/html"
          volumeMounts:
            - name: coverage-data
              mountPath: /coverage
```

(5) 注意事项  
- 副本多时确保 exec 文件名唯一（含 podName / 时间戳 / sessionId）。  
- 生产环境持续写入覆盖文件会有性能成本，建议在测试 / 预发环境开启。  
- 若在线 Agent 引发内存开销，使用 includes/ excludes 减少范围。

---

## 15. 目录与约定建议

```
/coverage
  raw/               # 保存原始 exec
  merged/            # merged.exec
  reports/html       # HTML 报告
  reports/xml        # XML（供平台扫描）
/baseline
  baseline.json
super-jacoco.yml
```

---

## 16. 性能与优化

- 缩小 instrumentation 范围（includes）避免第三方库浪费 IO。
- 频繁写 exec：避免使用网络文件系统高延迟。
- 多阶段流水线：可在单测阶段采集覆盖，集成测试再追加（append=true）。

---