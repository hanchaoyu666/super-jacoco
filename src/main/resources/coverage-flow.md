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