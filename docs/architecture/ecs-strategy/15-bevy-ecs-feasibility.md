# 15 · Bevy ECS feasibility

**Researched 8 December 2026 from public sources. Nothing was installed, built or run.** [Index](README.md) · [Options](02-architecture-options.md) · [Decisions](14-architecture-decision-records.md)

## Verdict

**Not now.** Bevy ECS is a good library, but the problem today is the absence of a simulation model, not its speed. If a trigger below is hit, use **`bevy_ecs` directly with a small custom bridge**, not `godot-bevy`.

## The three approaches

```mermaid
flowchart LR
    subgraph A["1. Godot-native (recommended)"]
        A1[Godot views] <--> A2[GDScript sim]
    end
    subgraph B["2. godot-bevy"]
        B1[Godot nodes] <--> B2[Bevy app inside Godot's loop, entities mirror nodes]
    end
    subgraph C["3. bevy_ecs + own bridge"]
        C1[Godot views] <--> C2[Small gdext bridge: commands in, change arrays out] <--> C3[Pure Rust sim crate]
    end
```

| Concern | 1. GDScript | 2. godot-bevy | 3. bevy_ecs + bridge |
| --- | --- | --- | --- |
| Maturity | Our code | One main maintainer; released version targets 4.6 | Both libraries current; bridge is ours |
| Godot 4.7.2 | Yes | Not officially | gdext has a 4.7 level |
| Build and deploy | None added | Rust, per-platform binaries | Same |
| Parallel scheduling | No | Yes; Godot calls pinned to main thread | Yes, or switched off |
| Sim/presentation boundary | By rule and test | Easy to blur: nodes become entities | Enforced by the language |
| Headless tests | Godot headless | Mostly needs Godot | Plain `cargo test`, fast |
| Persistent IDs | Ours | Ours | Ours: Bevy `Entity` values are not stable between runs |
| Save/load | Ours | Ours | Ours (serde), schema still ours |
| Thread safety | Simple | Enables gdext `experimental-threads` by default, which gdext warns may be unsound | Run single-threaded and stay safe |
| Entity to node sync | View binder | Automatic, transform focused | View binder over the bridge |
| Cross-language cost | None | Per access | Batch once per tick |
| Adopting gradually | Yes | Pulls toward an app-wide model | Yes, behind the command/change boundary |
| AI-assisted work | Agents know the codebase | Fast-moving APIs, easy to write outdated code | Compiler catches much; APIs still change about quarterly |

## Compatibility with this project

| Item | Finding |
| --- | --- |
| Versions | `bevy_ecs` 0.20.1 (Rust 1.95+), `godot` 0.5.6, `godot-bevy` 0.12.0 on Bevy 0.19 with Godot up to 4.6 |
| Licences | Bevy and godot-bevy MIT/Apache-2.0; gdext MPL-2.0 (changes to its own files must be shared) |
| Export targets | Presets today: Windows x86_64 and Android arm64. Your Mac needs a macOS arm64 build for the editor. gdext labels Android, iOS and Web **experimental** |
| Build setup | This Mac has no `cargo` or `rustc`. CI builds on Windows and would need Rust and the Android NDK. Windows can be cross-built with `cargo-xwin` |
| Android page size | Google Play requires 16 KB page support for native libraries from 2027-02-01 for updates targeting API 35+; this covers Terrain3D too. Relevant only if you publish there |
| Terrain3D | A separate GDExtension; no known conflict, **not tested**. The sim should not read terrain directly |
| Controllers, building, assets | Unaffected under approach 3; keep them in GDScript |
| Binary size | No documented figure found |

## Keeping the door open (cheap, do it anyway)

The recommended design already makes a later port possible: node-free rules, commands in, changes out, own IDs, versioned save. A port would rewrite the rule scripts, not the views or the saves.

## Triggers to revisit

All must be true for the first row, or the second:

1. On the budget phone, with level of detail and budgeting in place, simulation exceeds its [budget](10-performance-and-benchmarks.md#budgets) at an entity count the design actually needs; **and** a profile shows rule code, not drawing or view updates, is the cost; **and** someone will own Rust.
2. The design calls for tens of thousands of individually deciding agents.

## Proof of concept, if triggered

1. Port only Moisture and Growth to a Rust crate with `bevy_ecs`, single-threaded.
2. Bridge: `step(minutes)`, `submit(command)`, `drain_changes()` returning packed arrays, `save()` and `load()`.
3. Run the existing scenario tests against both implementations and compare results.
4. Build for macOS, Windows and Android in CI; record size, build time and frame cost on the phone.
5. Pass only if it is materially faster **on the phone** (suggested: five times) and all three builds are routine. Otherwise delete it.

## Sources

[bevy.org](https://bevy.org/) · [bevy_ecs](https://github.com/bevyengine/bevy/tree/main/crates/bevy_ecs) · [Entity ID docs](https://docs.rs/bevy_ecs/0.20.1/bevy_ecs/entity/struct.Entity.html) · [godot-bevy](https://github.com/bytemeadow/godot-bevy) · [godot-bevy book](https://bytemeadow.github.io/godot-bevy/) · [godot-rust](https://godot-rust.github.io/) · [gdext](https://github.com/godot-rust/gdext) · [Android page sizes](https://developer.android.com/guide/practices/page-sizes) · [cargo-xwin](https://github.com/rust-cross/cargo-xwin)

## Not verified

godot-bevy on Godot 4.7.2; any Rust build for this project; cross-language call cost on current versions or Android; binary size; Terrain3D coexistence. Pages were read through a summarising tool, so check exact wording before depending on it.
