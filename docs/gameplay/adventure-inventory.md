# Adventures and belongings

Solo play is the default. LAN development is deferred. Existing visiting and
shared-loot behavior is available through **Enable LAN** in Title Options →
Developer after pressing the title strawberry three times. The setting resets
when the game restarts. See [Roaming Atlas](roaming-atlas.md#play-with-one-friend).

Choose a Chibi from the Atlas to resume that Chibi's home adventure. Creating a
Chibi starts a fresh adventure, even when the name matches another Chibi.
Renaming keeps the same adventure. All profiles use the Rooftop Chibi model.
Old style and colour choices stay in the save. They have no effect on
appearance or abilities. Gear still uses each adventure's loadout.

Regions belong to an adventure. Travelling between them keeps the same
backpack, six shortcuts and equipped gear. Story progress and world unlocks
belong to the adventure and are shared with its group during developer LAN visits. Each Chibi has a private
loadout in each adventure. Visiting a friend restores the belongings that
friend's adventure holds for the visiting Chibi. Home equipment stays at home.

The Intro garden has a fixed strawberry pickup. Taking it leaves its saved
quantity in the garden, and the backpack keeps the accepted amount when you
travel or reopen the adventure.

The following rules guide future content. Natural resources have one shared
supply in either loot setting. Each resource has its own visible growth cycle.
The retained LAN setting allows the host to choose Shared or Instanced for ordinary treasure and story loot. Shared gives the group one allocation.
Instanced gives each eligible Chibi an allocation. Once a reward is created or
first claimed, its mode stays fixed. Changing the setting affects future
rewards. Previously granted claims cannot be collected again.

For future story content, essential equipment is granted to each eligible Chibi. Optional equipment
unlocks access to obtain it. Returning players receive simple entitlements and
a short personal introduction to new mechanics without repeating the group's
story. A shared story milestone can also include Chibis who join the adventure
for the first time later. Restricted rewards remain limited to their original
eligible Chibis. A shortcut stays assigned when its count reaches zero. It appears grey
and cannot be used until replenished. Clearing or replacing it takes priority.

The Gym uses a fresh practice loadout and pickups for each visit. Free access
to all practice gear is part of the planned equipment rules.
Practice cannot export items, equipment or adventure XP. The Gym's existing
simulation is retained. Permanent achievements, personal bests and cosmetic
rewards remain future work.

## Story integration

The adventure records equipment milestones with
`AdventureInventoryRecord.record_reward`. Pass `include_future_entrants`
only for shared story milestones that should apply to new arrivals. It defaults
to false. The initial eligible Chibis receive their grants in the milestone
commit. On admission in developer LAN or on restore, `apply_catch_up` applies any outstanding
shared milestones to the authenticated Chibi. Repeating it leaves the record
unchanged. Personal introductions remain pending until the adventure records their
completion with `complete_introduction`.
