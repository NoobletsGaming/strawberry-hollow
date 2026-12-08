# 07 · Emergent gameplay

**Proposed.** Examples only; none of this is story content. [Index](README.md) · [Components](04-entity-component-catalogue.md) · [Systems](05-system-catalogue.md)

## Pollination, with nobody referencing anybody

```mermaid
sequenceDiagram
    participant G as Growth
    participant N as Nectar
    participant D as Decision
    participant P as Pollination
    participant V as View
    G->>G: flower reaches mature
    N->>N: nectar fills
    D->>D: idle bee asks index for nearby nectar
    D->>D: sets Travel to that flower
    P->>P: on arrival, move pollen, take nectar, set seeds
    P-->>V: changed flower
    V->>V: show seed head
```

## Ladybug colour

```mermaid
sequenceDiagram
    participant Nd as Needs
    participant B as Task board
    participant D as Decision
    participant L as Ladybug data
    Nd->>Nd: colour falls below threshold
    B->>B: open "paint" task for that ID
    D->>B: idle painter fairy asks, scores, reserves
    D->>D: Travel to ladybug
    D->>L: finish "paint", colour restored
    B->>B: task done
    L-->>L: view re-tints spots
```

## The mechanisms

| Concern | Rule |
| --- | --- |
| Discovery | Agents query by *need or property* ("has nectar", "task of kind water"), never by class |
| Reservation | Only the task board writes `reserved_by`. It expires, so a lost agent cannot hold a task forever |
| Priority | A small utility score: urgency × skill ÷ distance, plus a preference for finishing what was started |
| Environment | Rain, season and time are world values every rule may read |
| Events | Notifications after the fact. Nothing depends on receiving one |
| Resources | Nectar, water and silk are numbers that are taken and refilled |
| Player | The same commands fairies use. Watering a plant closes the task |
| Failure | Target gone or no longer needing it: drop the task, go idle, rescore |
| Degradation | If decisions run out of budget, agents wait a little longer; plants still grow |

## Cosy, not chores

- Neglect **pauses or softens**, never destroys: a thirsty flower droops and stops growing; it does not die.
- Fairies eventually handle tasks without the player. Helping makes it faster and visible.
- Neglect opens something: a faded ladybug invites painting a new pattern; unvisited blooms attract a different visitor.
- No task list nagging the player. The world shows need through how things look.

## Combinations that come free

These need no pairwise code once the rules above exist:

- Rain closes watering tasks, so fairies turn to other work.
- A new nectar-bearing definition is visited by bees the day it is added.
- Planting more flowers near one another raises pollination there.
- A tired bee rests, so a patch seeds more slowly, which the player can notice and help.

## Watch for

Rules feeding each other can run away (endless seeding) or stall (every agent waiting). Give every producing rule a cap, and test long headless runs with fixed seeds for both ([09](09-debugging-and-tooling.md)).
