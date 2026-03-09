# Symphony for Emacs (symphony.el)

An Emacs implementation of the [Symphony Service Specification](https://github.com/openai/symphony/blob/main/SPEC.md).

Symphony is a service designed to automate coding tasks using autonomous AI agents. This Emacs package allows you to run Symphony orchestration directly within your favorite editor, managing the lifecycle of coding agents, tracking issues, and monitoring work progress through a non-blocking UI.

## Core Features (Roadmap)

- **Autonomous Orchestration**: Polls issue trackers (Linear, GitHub) and dispatches agents to solve them.
- **In-Repo Policy**: Configures agent behavior via `WORKFLOW.md` files within your repositories.
- **Process Management**: Robust management of external agent processes using Emacs' asynchronous process API.
- **Dashboard UI**: A dedicated buffer to monitor active sessions, token usage, and agent logs.
- **Extensible Backends**: Support for multiple issue trackers and agent types.

## Prerequisites

- Emacs 28.1 or later.
- A compatible coding agent (e.g., `codex-app-server` or similar JSON-RPC agents).
- API keys for your issue tracker (configured via `auth-source`).

## Installation

(Coming soon)

## Contributing

Contributions are welcome! Please refer to [SPEC.md](./SPEC.md) for implementation details.
