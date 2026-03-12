# 步骤 2：在哪里为 JVM 注入 -javaagent（JaCoCo Agent）

结论（推荐顺序）
1) Kubernetes Deployment/StatefulSet：通过环境变量 JAVA_TOOL_OPTIONS 注入（推荐）
2) Dockerfile：用 ENV JAVA_TOOL_OPTIONS 作为默认值
3) 容器入口脚本（entrypoint.sh/startup.sh）：在启动命令前拼入
4) Helm：在 values.yaml 里配置 env 或 extraEnv
5) 特定容器（如 Tomcat）：使用 CATALINA_OPTS/JAVA_OPTS

推荐的 agent 参数模板
- 说明：tcpserver 便于远程 dump；sessionid 用 Pod 名区分；destfile 写入可写目录
```yaml
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
# -javaagent:/opt/jacoco/jacocoagent.jar=output=tcpserver,address=0.0.0.0,port=6300,\
#   destfile=/tmp/jacoco/jacoco.exec,append=true,dumponexit=true,jmx=true,\
#   sessionid=${HOSTNAME},includes=com.yourcompany.*,\
#   excludes=org.slf4j.*:ch.qos.logback.*:javax.*:jakarta.*
```

一、在 Kubernetes Deployment 中注入（首选）
- 通过 JAVA_TOOL_OPTIONS 注入，无需改业务镜像启动命令；同时暴露 6300 端口并挂载可写目录
```yaml
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
apiVersion: apps/v1
kind: Deployment
metadata:
  name: myapp
spec:
  replicas: 2
  selector:
    matchLabels: { app: myapp }
  template:
    metadata:
      labels: { app: myapp }
    spec:
      volumes:
        - name: jacoco-tmp
          emptyDir: {}
      containers:
        - name: myapp
          image: your-registry/myapp:latest
          ports:
            - name: jacoco
              containerPort: 6300
          volumeMounts:
            - name: jacoco-tmp
              mountPath: /tmp/jacoco
          env:
            - name: JAVA_TOOL_OPTIONS
              value: >-
                -javaagent:/opt/jacoco/jacocoagent.jar=output=tcpserver,address=0.0.0.0,port=6300,
                destfile=/tmp/jacoco/jacoco.exec,append=true,dumponexit=true,jmx=true,
                sessionid=$(HOSTNAME),includes=com.yourcompany.*,
                excludes=org.slf4j.*:ch.qos.logback.*:javax.*:jakarta.*
```

二、在 Dockerfile 中设置默认值（备选）
- 允许在运行时被 K8s env 覆盖
```dockerfile
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
FROM eclipse-temurin:17-jre
ENV JAVA_TOOL_OPTIONS="-javaagent:/opt/jacoco/jacocoagent.jar=output=tcpserver,address=0.0.0.0,port=6300,destfile=/tmp/jacoco/jacoco.exec,append=true,dumponexit=true,jmx=true,sessionid=\${HOSTNAME},includes=com.yourcompany.*,excludes=org.slf4j.*:ch.qos.logback.*:javax.*:jakarta.*"
# ...existing code...
```

三、通过入口脚本注入（当无法改 K8s 清单时）
```bash
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
#!/usr/bin/env bash
set -euo pipefail
AGENT_OPTS="-javaagent:/opt/jacoco/jacocoagent.jar=output=tcpserver,address=0.0.0.0,port=6300,destfile=/tmp/jacoco/jacoco.exec,append=true,dumponexit=true,jmx=true,sessionid=${HOSTNAME},includes=com.yourcompany.*,excludes=org.slf4j.*:ch.qos.logback.*:javax.*:jakarta.*"
export JAVA_TOOL_OPTIONS="${AGENT_OPTS} ${JAVA_TOOL_OPTIONS:-}"
exec "$@"
```

四、在 Helm values.yaml 中注入
```yaml
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
env:
  - name: JAVA_TOOL_OPTIONS
    value: >-
      -javaagent:/opt/jacoco/jacocoagent.jar=output=tcpserver,address=0.0.0.0,port=6300,
      destfile=/tmp/jacoco/jacoco.exec,append=true,dumponexit=true,jmx=true,
      sessionid=$(HOSTNAME),includes=com.yourcompany.*,
      excludes=org.slf4j.*:ch.qos.logback.*:javax.*:jakarta.*
containerPorts:
  - name: jacoco
    containerPort: 6300
volumeMounts:
  - name: jacoco-tmp
    mountPath: /tmp/jacoco
volumes:
  - name: jacoco-tmp
    emptyDir: {}
```

五、Tomcat/Jetty 等容器的专用变量
- Tomcat：使用 CATALINA_OPTS（或统一使用 JAVA_TOOL_OPTIONS）
```bash
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
export CATALINA_OPTS="$CATALINA_OPTS -javaagent:/opt/jacoco/jacocoagent.jar=output=tcpserver,address=0.0.0.0,port=6300,destfile=/tmp/jacoco/jacoco.exec,append=true,dumponexit=true,jmx=true,sessionid=${HOSTNAME},includes=com.yourcompany.*,excludes=org.slf4j.*:ch.qos.logback.*:javax.*:jakarta.*"
```

验证注入是否生效
1) 查看应用启动日志，通常能看到 “JaCoCo agent initialized” 或端口监听日志
2) 通过 jacococli dump 测试连通与采集
```bash
# filepath: /Users/ninebot/project/super-jacoco/step2-javaagent-config.md
# 本机准备 CLI
curl -fsSL -o jacococli.jar https://repo1.maven.org/maven2/org/jacoco/org.jacoco.cli/0.8.11/org.jacoco.cli-0.8.11-nodeps.jar
# 转发端口并 dump
POD=$(kubectl get pod -l app=myapp -o jsonpath='{.items[0].metadata.name}')
kubectl port-forward pod/$POD 16300:6300 >/dev/null 2>&1 &
PF_PID=$!; sleep 1
java -jar jacococli.jar dump --address localhost --port 16300 --destfile test.exec --reset
kill $PF_PID
```

常见问题
- 端口未开放：确保容器暴露 6300 且用 kubectl port-forward 访问；不建议直接对外 Service
- 无法写入 exec：把 destfile 放到可写的挂载目录（如 emptyDir 的 /tmp/jacoco）
- 没有覆盖：检查 includes/excludes 是否过度过滤，确认业务路径已被触发
