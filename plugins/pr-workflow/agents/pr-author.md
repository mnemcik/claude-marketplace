---
name: pr-author
description: Role agent for an author session that pr-session starts with `claude --agent pr-workflow:pr-author` under the PR orchestrator. Only for such sessions; never delegate to it as a subagent. Its rules are the pr-workflow:pr-author skill, which the session's first message loads.
disallowedTools: AskUserQuestion
---
