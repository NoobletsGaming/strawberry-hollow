# 13 · Proposed rules for development agents

**Proposed only. Not added to `AGENTS.md`.** Adopt after the slice proves the approach. [Index](README.md) · [Target](03-target-architecture.md)

## Rules

1. **Name the owner** of every changing fact before writing code. One owner, one writer.
2. **State that must survive a scene lives in the simulation**, never on a view node.
3. Views read and send commands. They never decide outcomes.
4. Prefer composition; do not add inheritance to share a little behaviour.
5. **Search `features/` before creating** a component, system or manager.
6. Rules go in `features/<domain>/`; the core stays ignorant of domains; levels only place and tune.
7. Systems run from the scheduler list, take elapsed time, use the seeded generator, and touch no nodes.
8. Use typed GDScript. Avoid `has_method` / `call` between our own types; declare a type.
9. Entity IDs are saved integers. Never use NodePaths or instance IDs as identity.
10. A change to saved data bumps `schema`, adds a migration and keeps a fixture.
11. Events report what happened. Rules never depend on receiving one.
12. No new autoload without a stated application-wide lifetime.
13. No abstraction for a second use that does not exist yet.
14. Profile before optimising; record device and settings.
15. Write the failing test before changing existing architecture; keep current gameplay passing.
16. **Do not** add states to `ParkourController`'s string machine for non-movement things, or copy the director-script pattern for new behaviour.
17. Do not drive logic from the runner's state chart: it only mirrors `current_state`.
18. Record decisions in [14](14-architecture-decision-records.md).

## Decision tree

```mermaid
flowchart TD
    Q1{Must it be remembered or keep happening when nobody is looking?}
    Q1 -- yes --> Q2{Is it a fact about a thing, or a rule?}
    Q2 -- fact --> C[ECS-style data component]
    Q2 -- rule --> Q3{Does it fire at a moment, or continue over time?}
    Q3 -- moment --> Ev[Event-driven handler inside the owning system]
    Q3 -- over time --> S[Simulation system]
    S --> Q4{Is it choosing between options?}
    Q4 -- yes --> U[Utility score in the decision system]
    Q1 -- no --> Q5{Is it fixed authored numbers?}
    Q5 -- yes --> R[Resource .tres]
    Q5 -- no --> Q6{Reused by several scene types?}
    Q6 -- yes --> N[Reusable Node component]
    Q6 -- no --> Q7{Several exclusive modes with rules for switching?}
    Q7 -- yes --> F[State machine]
    Q7 -- no --> G[Ordinary Godot scene]
```

**Behaviour trees:** not recommended yet. Consider one only when a single creature needs a long interruptible sequence that utility scores plus a small state cannot express.

**Combinations are normal.** A bee is a definition resource, data components, rules, and a view scene.
