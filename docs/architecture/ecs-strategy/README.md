# Architecture audit and ECS strategy

**Status: Proposed · 8 December 2026 · Audited `main` at `cf78fe0`.** The audit changed no code. Since then, with your approval, only [T01](11-migration-roadmap.md#t01--stop-the-room-save-overwriting-itself) (the room save bug) has been fixed, uncommitted. Nothing else is approved or implemented.

**Short answer:** build the living world as plain data plus small rule scripts, separate from scenes, in typed GDScript. Use the ECS *idea*, not an ECS library. Keep Bevy as a measured later option. Everything else stays normal Godot.

## Reading order

Start with the first two. Read the rest when you need them.

| # | Document | Question it answers |
| --- | --- | --- |
| 00 | [Executive summary](00-executive-summary.md) | What is ECS, what should we do, and why? |
| 03 | [Target architecture](03-target-architecture.md) | How would it work, and where do files go? |
| 01 | [Current architecture audit](01-current-architecture-audit.md) | What does the code do today? |
| 02 | [Architecture options](02-architecture-options.md) | What else was considered? |
| 04 | [Entity and component catalogue](04-entity-component-catalogue.md) | What data does a thing carry? |
| 05 | [System catalogue](05-system-catalogue.md) | Which rules run, when, in what order? |
| 06 | [World simulation strategy](06-world-simulation-strategy.md) | How does it scale and run off-screen? |
| 07 | [Emergent gameplay](07-emergent-gameplay.md) | How do interactions arise? |
| 08 | [Persistence](08-persistence-strategy.md) | IDs, saves and versions |
| 09 | [Debugging and tooling](09-debugging-and-tooling.md) | How do we see inside it? |
| 10 | [Performance and benchmarks](10-performance-and-benchmarks.md) | What was measured? |
| 11 | [Migration roadmap](11-migration-roadmap.md) | Which tasks, in what order? |
| 12 | [Vertical slice](12-vertical-slice-specification.md) | What is the first proof? |
| 13 | [Agent rules](13-agent-architecture-rules.md) | What should future agents follow? |
| 14 | [Decision records](14-architecture-decision-records.md) | What was decided, and what is open? |
| 15 | [Bevy ECS feasibility](15-bevy-ecs-feasibility.md) | Should we use Rust and Bevy? |

## How to read claims

- **Verified**: read in the code, or run and measured, on the audited revision.
- **Researched**: from a public primary source on 8 December 2026, not tried here.
- **Recommendation**: a proposal.
- **Assumption** and **Open**: not established; needs a measurement or your decision.

## Limits of this audit

- First Steps story, scenes, dialogue and route are deliberately not described, to keep your blind playthrough intact. Its code is discussed by class and pattern only.
- Nothing was measured on Android or Windows.
- A separate Codex session was editing `AGENTS.md`, `changelog.md` and `.github/` in the same checkout during the audit (an issue-first workflow, uncommitted). Those files were left alone. Line references are to code that session did not touch.
- No `changelog.md` entry or `docs/README.md` link was added, because the brief rules out changing existing documentation.
