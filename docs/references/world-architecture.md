# World and scene architecture

Strawberry Hollow is currently single-player first. LAN work is deferred during
game and world development. Existing [LAN play](../gameplay/roaming-atlas.md#play-with-one-friend)
is available through a session-only developer setting. The ownership and
command rules below apply to systems that commit durable world edits.

## Ownership map

| Owner | Owns | Contract |
| --- | --- | --- |
| Input and presentation | Input interpretation, placement preview, focus, HUD, sound, and pending feedback | Convert desktop and touch input into the same typed intent. Presentation may preview and request work, but does not authorize or commit it. |
| Actor controller | One actor's motion, current activity, expression arbitration, and locally accepted job state | Expose typed commands such as `request_move_to()` or `request_expression()`. Report outcomes such as arrival, blockage, and interruption. A job asks the movement owner to act; it does not mutate movement internals. |
| Loaded world session (`WorldSession`, `addons/sh_sim`) | Shared world clock, world edits, occupancy, persistent worker jobs, and operations spanning world and player records | When a level adds durable gameplay, bind guest requests to the authenticated actor and validate at the host authority. Keep authored chunk presentation independent of that authority. |
| Player record | Inventory and progression for one stable player ID | The world operation applies material debit and eligible credit together with its world edit. Other players cannot write this record by editing a view or sending a client-provided identity. |
| Chunk view | Live nodes and local presentation for one loaded area | Rebuild from authored placements plus current world records. It may unload and reload without changing durable state. |
| Authored definitions | Shared feature scenes and designer-authored parameters | Supply reusable, versioned definitions. Chunks own placements and local tuning. Runtime edits are saved as records or deltas, not mutations to shared definitions. |
| App-lifetime services | Application concerns such as user preferences | Use an Autoload only when the lifetime and responsibility are truly application-wide. `GameSettings` is an existing example; it is not a substitute for a loaded-world authority. |

The loaded world, not the current chunk node tree, owns shared truth. A node represents a live view or behavior. Persist stable IDs and plain data; rebuild scene instances from that data. The shared world clock is the source for time-based growth and schedules, including while chunks are unloaded. An editor preview evaluates a chosen time without advancing the live clock. See [world streaming and time](world-streaming-and-time.md) and [world authoring](world-authoring-and-editor.md).

## Local scene communication

Use **Signal Up, Call Down** as a local scene convention, with ownership more important than node-tree shape:

- A scene owner or coordinator injects the references a reusable child needs, then calls typed methods to request work. The child does not find its world with `get_parent()` or a hard-coded ancestor path.
- A child emits a typed signal for an outcome it owns. A common owner wires sibling observers when they need that fact.
- A reusable scene does not discover its environment through hard-coded ancestor paths. Pass the needed reference, data, callable, or NodePath from its owner.
- A signal is an in-process notification. It does not validate input, commit a transaction, guarantee delivery to a future subscriber, or cross a network boundary.
- Keep required writes on an explicit command API. Use signals to let HUD, audio, and other observers react after the owner has resolved the command.

This describes responsibility, not a ban on every child-to-owner method call. “Signal Up” and “Call Down” describe who owns the relationship, not a requirement that a signal literally travel one node level. Prefer a signal for an outcome that observers may independently present. Prefer an explicit call to an injected service for a command, query, or operation that returns a result. Avoid circular signal graphs; introduce a coordinator that owns the interaction.

Use scene-scoped signal connections for scene-scoped facts. A global bus is appropriate only for facts whose observers and lifetime genuinely span scenes. For a loaded-world event, the world session can publish a typed, scoped fact; chunks and HUDs subscribe while their views exist. Do not use a global signal bus as the storage layer or as a replacement for a queryable snapshot.

Godot signal delivery is local and synchronous by default. `CONNECT_DEFERRED` schedules the callback for idle time; it does not make a command transactional or persistent. Choose deferred delivery for a concrete tree or physics timing need, not to hide an ownership or initialization bug. See the Godot 4.7 [scene organization](https://docs.godotengine.org/en/4.7/tutorials/best_practices/scene_organization.html), [Signal](https://docs.godotengine.org/en/4.7/classes/class_signal.html), and [Object connection flags](https://docs.godotengine.org/en/4.7/classes/class_object.html#enumerations) references.

## State snapshots and notifications

A notification says that an owned state changed. It is not the state itself. Keep the current owner queryable through a snapshot or read API, then use a signal to prompt views to refresh. A late subscriber must be able to recover by reading current state; it cannot depend on an earlier signal being replayed.

When binding or reconnecting a view:

1. Resolve the current owner and read its snapshot, including a stable revision or sequence when the data can change concurrently.
2. Subscribe to scoped changes and apply only changes newer than the snapshot. If the contract cannot close the read/subscribe race atomically, subscribe first, buffer changes, read the snapshot, then apply newer revisions.
3. On a revision gap, invalid owner, or stale view, request a fresh snapshot instead of guessing missing state.
4. Disconnect from a previous emitter when retargeting, and release view-owned observers when the view unloads. A late subscriber must never need an old signal to reconstruct the world.

Godot drops a connection when the connected Callable's object is freed. Rebinding to a different still-live emitter is a separate lifecycle event: explicitly disconnect the old connection, guarding with `is_connected()`. Capturing lambdas have their own captured references and are harder to inspect and clean up; prefer named methods for persistent scene wiring, or retain and disconnect the exact Callable when its owner changes. `CONNECT_REFERENCE_COUNTED` permits repeated identical connections and decrements on disconnect; it is not a general leak fix. Avoid duplicate connections and use `CONNECT_ONE_SHOT` only for genuinely one-time listeners. These are local signal rules, not network reliability guarantees.

## Authority and multiplayer contract

Keep the operation API independent of scene nodes and transport. The current LAN session admits one guest and shares live player presence. Future durable world operations should resolve the acting player from that admitted peer before applying a command.

For a durable operation, define:

- Stable world, player, actor, target-object, and request/edit identities. Scope a request ID to the world and acting player.
- The inputs and validation context: current reach, terrain, permissions, unlocks, inventory, occupancy, and expected object revision where relevant.
- A typed result for accepted or rejected work. Return a rejection reason without making partial durable writes.
- An idempotency rule: retrying an accepted request returns its recorded result and cannot repeat the debit, placement, delivery, or credit.
- A commit boundary for every record that must change together. If storage spans files, specify crash recovery or a journal before relying on atomicity.
- A versioned snapshot and ordered accepted change records for client views. Private inventory and progression stay scoped to their player. Shared placements, occupancy, clock, and villager state are published as shared world state.

The LAN command adapter is a transport boundary. Validate every request on the host and publish accepted state after commit. A guest may show a local preview or pending indicator, but it does not announce durable success before the host result. Serialize typed placement and job results to dictionaries at that boundary. Scene-tree signals can refresh local views after the local owner commits; they do not replace host validation, serialization, revision handling, or persistence.

### Development policy

New features need a complete solo path. Keep player and world records separate,
use stable identities for durable objects and actors, and expose commands that
a future host can validate before applying changes. Keep authoritative state
with the appropriate owner. LAN synchronization, multiplayer UI and multiplayer
acceptance checks are deferred unless the owner requests them.

Press the title strawberry three times, then turn on **Enable LAN** in Title Options → Developer.
The setting resets on process restart. Run `-- --lan` for LAN tests or
`-- --all` for all tests including diagnostics. The normal suite covers
offline behavior and the disabled LAN boundary.

### LAN sessions and regions

The loaded region owns its spawn, presence adapter, and peer avatars. The transport owns admission, the authenticated roster, and the active region identifier. The pause journal reads that roster and the region details. The two fixed-lighting levels publish **Daytime**.

A level attaches its region to the transport solo: `ColonyLan.attach_region()` records the region and presence bridge but binds no port. With the developer LAN setting enabled, the player opts in with **Open to LAN** in the strawberry tab, which `LanRegionSession` turns into `ColonyLan.open_to_lan()`. The transport reports `hosting_state` as `solo`, `starting`, `open` or `failed`, with a typed reason such as `port_unavailable`, through `hosting_state_changed`. Views read `hosting_snapshot()` when they bind, as described in [state snapshots and notifications](#state-snapshots-and-notifications). A failed open stays failed until the player retries; nothing rebinds in the background. `close_lan()` drops any guest with `host_exited`, releases the port and keeps the region attached for solo play. It is refused while a region transfer is committing. Detaching the region, as on return to title, ends hosting. Hosting is never saved. The `/lan status | open | close` developer command sends the same request as the strawberry tab.

A host-led transfer keeps the LAN visit for a guest who follows and binds it to the destination region once it is ready. The guest's transfer screen stays available while the source scene unloads. The host owns the offer deadline, and destination spawn data comes from the new level. Movement and scene-bound views are scoped to the active region. Temporary reconnect applies to the live visit. Ending the session closes admission and returns the guest to their Atlas.

## Historical Valley LAN save and reconnect behavior

In the retired prototype, the host's Valley save owned shared colony state. The Valley started in Private. Switching it to Public admitted one friend, who saw the shared saved placements and supplies. Switching to Private ended the visit and let the host keep playing. Each guest's inventory, shortcuts, XP, and unlocks were restored when that guest rejoined the same Valley. If the connection dropped or the host closed the Valley, the guest could wait to reconnect or return to the Atlas. After the host reopened the same Valley and made it public again, the waiting guest could rejoin, while the host continued playing if the guest left.

The project retired the prototype save format without migration. General durable progress and reconnect snapshots follow [state snapshots and notifications](#state-snapshots-and-notifications) and [activity progression](activity-progression.md). Future shared edits follow [colony-building transaction rules](colony-building.md#commit-player-edits).

## Existing Chibi seams

- A level controller can pass a level-owned area heading through `TouchControlsHUD.bind_journal_level_progress()`.
- The destination session binds inventory and presentation to the local Adaptive player. The character owns motion and exposes accepted movement through its read view.
- `WorldSession` (`addons/sh_sim`) is the loaded world session. `LivingWorld.open()` creates it as a child of each level root, the level hands it down with `bind_world_session()`, and it is freed with the level on any scene change. It saves with reason `level_exit` when it leaves the tree. See the [sh_sim README](../../addons/sh_sim/README.md).
- `WorldEvents` is the loaded world's scoped event bus (`addons/sh_events`), owned by the session's `WorldEventsService` and released with the level. It carries typed announcements such as `item_picked_up` and `plant_bloomed`. See [living world: the event bus](../../features/living_world/README.md#the-event-bus).
- `GameSettings` is an app-lifetime Autoload for preferences and wardrobe records. Do not put per-world mutable state there just because it is globally reachable.

## Related design references

- [World streaming and time](world-streaming-and-time.md) owns clock, chunk, and measurement rules.
- [Colony building](colony-building.md) owns placement eligibility, edit records, transaction requirements, historical planting behavior, and open terrain-edit decisions.
- [Activity progression](activity-progression.md) owns completion credit and per-player XP records, including the open co-op credit rule and the historical [Colony Craft balance](../player-skils/colony-craft.md#retired-prototype-balance-evidence).
- [Actor state machines](actor-state-machines.md) describes current runner motion and expression ownership, plus typed transition defaults for future actor and villager jobs.
- [Godot signal architecture](../../.agents/skills/godot-master/references/signal-architecture.md) covers signal syntax, lifetimes, and connection details.

## Adventure identity and save ownership

The Atlas wardrobe selector identifies a local appearance record. The
`AdventureIdentity` autoload maps each selector to a stable, separately
generated Chibi UUID and home-adventure UUID. Editing a wardrobe record keeps
that mapping. A new selector gets a new mapping, even with identical looks.
The app-scope `adventure_identities` record stores version 1 mappings. UUIDs
are canonical lowercase strings and must be unique across both fields.
An unreadable or conflicting record cannot be replaced by a fresh mapping.

The active adventure normally resolves to the selected Chibi's home. A LAN
visit can bind the host's adventure for the session without changing the home
reference. The connection must resolve the visiting Chibi against the host's
records before accepting private commands. Display names, appearance and peer
numbers are never save keys. A local UUID is a recognition key, not proof of
account ownership. Conflicting identities require rejection and explicit
resolution. Cross-device recovery and account authentication are future work.

`WorldSession.world_id` remains the authored destination ID, including the
simulation seed. The save service opens
`user://worlds/adventures/<adventure UUID>/levels/<destination>/`. The shared
clock is stored at the adventure root and follows the same adventure across
regions. Gym practice keeps its existing `worlds/rooftop_gym` simulation and
legacy clock. Guests never open host save files locally. Existing level-only
saves and the old app clock remain untouched. Their ownership is ambiguous,
so no automatic migration assigns them to a Chibi. Version 1 starts fresh
adventures; any future import needs an explicit owner decision.

See [adventures and belongings](../gameplay/adventure-inventory.md) for the
player-facing rules and [living world](../../features/living_world/README.md)
for the session lifetime.

### Recovery and LAN recognition

The adventure inventory record uses one versioned save for the private
loadouts and shared pickup balances. Version 1 accepts the older three-slot
shortcut shape and pads it to six. An unknown item or equipment definition
blocks restoration of that loadout and prevents an overwrite. A readable
backup may recover a truncated primary. A newer primary prevents a downgrade
even when an older backup is available. Unreadable primary and backup files
remain untouched.

The host binds each guest Chibi UUID to the device token hash derived by the
LAN transport. A device may use multiple Chibis. A conflicting token or the
host’s own Chibi ID is rejected. The binding is persisted before admission.
This recognizes the same local device on reconnect. It provides no account
recovery, cross-device transfer, or proof of identity for a first-time
unbound UUID.
