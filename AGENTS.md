# Coding Agents in Symphony-el

Symphony is agent-agnostic. It serves as an orchestrator that can manage any coding agent that adheres to the Symphony Agent Protocol.

## Supported Agent Types

1.  **Local Agent Subprocesses**: Agents that run as local processes (e.g., `codex-app-server`, `open-devin-cli`).
2.  **Containerized Agents**: Agents running inside Docker or similar isolation (Future roadmap).

## Communication Protocol

`symphony.el` uses JSON-RPC over `stdin`/`stdout`. This is the most robust way to communicate with external processes from Emacs.

### Initialization Sequence

1.  **Spawn**: Emacs calls `make-process` to start the agent.
2.  **Initialize**: Emacs sends an `initialize` request with the `rootUri` of the isolated workspace.
3.  **Initialized**: Agent responds with its capabilities.
4.  **Start Thread**: Emacs starts a new conversation thread with `thread/start`.
5.  **Submit Turn**: Emacs submits the first "turn" (the prompt and issue description) with `turn/start`.

### Token & Telemetry Tracking

Agents should report their token usage and progress via notifications or in the `turn/completed` response. Emacs tracks these for display in the dashboard.

## Configuring Agents via `WORKFLOW.md`

Repisitory-specific agent configuration is handled in the YAML frontmatter of `WORKFLOW.md`. This allows different projects to use different agents (e.g., a Python project using a Python-specialized agent).

```yaml
agent: my-specialized-coding-agent
concurrency: 1
hooks:
  after_create: "poetry install"
```
