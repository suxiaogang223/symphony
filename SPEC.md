# Symphony-el Specification

This document defines the implementation details for `symphony.el`, an Emacs-native orchestrator for autonomous coding agents.

## Core Concepts

Symphony follows an orchestration-execution split. The Emacs package handles the scheduling, tracking, and process management, while external agents perform the actual coding tasks.

### 1. In-Repo Configuration (`WORKFLOW.md`)

Each repository must contain a `WORKFLOW.md` in its root directory. This file uses YAML frontmatter to define the agent's behavior and environment:

```markdown
---
# The agent to use for this project
agent: codex-app-server
# Polling interval in seconds
poll_interval: 60
# Max concurrent agents for this project
concurrency: 2
# Workspace preparation hooks
hooks:
  after_create: "npm install"
  before_run: "git checkout -b symphony/{{issue_id}}"
---

# Agent Instructions (The Prompt)

You are a coding agent. Your goal is to solve the following issue:
{{issue_description}}
```

### 2. The Orchestration Loop

Emacs implements a non-blocking poll loop via `run-at-time`:

1.  **Reconcile**: Check all running sessions. If a task's status in the tracker has changed (e.g., closed), terminate the agent process.
2.  **Fetch**: Query the issue tracker for new items in the "Todo" or "In Progress" states.
3.  **Dispatch**: If there is capacity (based on `concurrency`), spawn a new agent for the highest priority issue.

### 3. Agent Protocol (JSON-RPC)

Emacs communicates with agents over `stdin`/`stdout` using line-delimited JSON-RPC. The sequence of messages follows the Symphony standard:

1.  `initialize` (Emacs -> Agent)
2.  `initialized` (Agent -> Emacs)
3.  `thread/start` (Emacs -> Agent)
4.  `turn/start` (Emacs -> Agent)
5.  `turn/completed` (Agent -> Emacs) or `turn/failed`

### 4. Workspace Management

For each session, `symphony.el` creates a temporary, isolated workspace directory. The agent operates within this directory to prevent accidental side effects on the user's primary workspace.

### 5. UI Components

*   **Symphony Status**: A `tabulated-list-mode` buffer showing all active and pending sessions.
*   **Session Logs**: Individual buffers for each agent's stdout/stderr, providing visibility into the agent's actions.

## Data Structures (ELisp)

`symphony.el` utilizes EIEIO for structured data management:

*   `symphony-issue`: Represents a task from the tracker.
*   `symphony-session`: Represents an active agent process and its associated task metadata.
*   `symphony-tracker`: A base class for tracker backends (Linear, GitHub).
