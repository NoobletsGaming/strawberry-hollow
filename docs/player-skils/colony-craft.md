# Colony Craft

This page records the retired First Steps prototype’s balance. The current Valley is a nature and movement test level. See [current Valley gameplay](../gameplay/first-steps-valley.md).

## Retired prototype balance evidence

The prototype used the following Colony Craft values:

| Accepted action | Historical award or cost |
| --- | --- |
| Gather action | 4 XP per successful action, even when it added multiple items. |
| Plant a tree | 6 XP to the player who planted it. Any of the eight Valley tree species used the same award. |
| Build a structure | 10 XP to the player who completed the build. |
| Trail Bench unlock | At 20 cumulative XP, Colony Craft reached level 2 and automatically unlocked the Trail Bench. |
| Trail Bench recipe | 2 River Pebbles and 1 Branch Wood. |
| Supply Bin | Available from the start and cost 3 Branch Wood. |

Four successful plantings therefore reached 24 XP and crossed the Trail Bench threshold. The initial seed grant and later tree growth awarded no XP. The planting grant, placement validation, and growth behavior are preserved as [historical planting prototype rules](../references/colony-building.md#historical-planting-prototype).

## Prototype award and record rules

Each player kept their own Colony Craft XP and unlocks in a record keyed by that player's stable ID. Accepted work had a stable completion identity. Rejected or cancelled work and villager deliveries awarded no player XP. Retrying an accepted completion returned its recorded result without another award.

Unlock thresholds were evaluated automatically as cumulative XP changed. An award crossing a threshold granted the corresponding unlock once, including when a larger award crossed more than one threshold. Reusable record and completion-credit requirements live in [activity progression](../references/activity-progression.md).

Accepted planting and building were subject to authoritative validation. Material debit, the durable world edit, and eligible player credit were committed together. The reusable transaction contract is in [colony building](../references/colony-building.md#commit-player-edits) and [world architecture](../references/world-architecture.md#authority-and-multiplayer-contract).

The co-op rule for assigning credit to shared work remains an open design decision. See [activity progression](../references/activity-progression.md#open-co-op-credit-decision).
