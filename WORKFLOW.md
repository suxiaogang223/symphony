---
agent: codex-app-server
poll_interval: 60
concurrency: 1
hooks:
  after_create: "git init"
---

You are a coding agent. Your goal is to solve the following issue:
{{issue_description}}
