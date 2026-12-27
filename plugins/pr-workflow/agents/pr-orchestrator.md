---
name: pr-orchestrator
description: Role agent for the PR orchestrator session, started by pr-session with `claude --agent pr-workflow:pr-orchestrator` (the first one by the owner's command in the README, a successor by its predecessor). Only for such sessions; never delegate to it as a subagent. Its rules are the pr-workflow:pr-orchestrator skill, which the session's first message loads.
---
