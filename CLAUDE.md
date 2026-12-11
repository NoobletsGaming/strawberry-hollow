# Claude sessions

Read [AGENTS.md](AGENTS.md) first and follow it: the issue-first workflow, branch and commit rules, test runner and world rules all apply to Claude sessions too.

Before working on a target, open the project's agent skills in [`.agents/skills/`](.agents/skills/) that match it (the table under "Chibi skills" in `AGENTS.md` says which), and read the references they link.

Where `AGENTS.md` says to delegate to GPT-6 Luna, a Claude session does the work itself and may hand well-specified, bounded pieces to a smaller Claude model, keeping ownership of the design and reviewing what comes back.

Ask the user before changing `AGENTS.md` or creating a skill.
