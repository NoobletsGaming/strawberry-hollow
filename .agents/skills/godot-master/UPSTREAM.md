# Godot Master upstream source

Divergent AI authors [Game Dev Agentic Skills](https://github.com/thedivergentai/Game-Dev-Agentic-Skills).

Chibi vendors Godot Master and Godot Version Migration from the upstream [skill collection at `db004d74c40686ca2f7a35fe067b119a9cda593e`](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/tree/db004d74c40686ca2f7a35fe067b119a9cda593e/skills).

The upstream repository's [GNU Lesser General Public License v3.0](LICENSE) applies to both packages. Chibi links the hub to the local migration guide and links migration examples to the hub's bundled scripts. The [skill consolidation commit `a8e95d2`](https://github.com/countnoobula/chibis-playground/commit/a8e95d2eb19f629c08ee38c3756a22a49fbb5204) records the vendored hub setup.

Chibi maintains a shorter hub and [module index](references/module-index.md), plus targeted corrections to the signal, rendering, physics, loading, and migration guidance and their affected examples. The [signal-up example](scripts/signal_architecture_signal_up_call_down_pattern.gd) is a runnable Chibi-specific demonstrator: injected authority, typed command result, post-commit local notification, snapshot recovery for a late view, and replay without a second signal. It preserves the upstream pattern while modeling the current Chibi boundary. The [world-architecture and Godot skills commit `641963a`](https://github.com/countnoobula/chibis-playground/commit/641963a5e69f7b02ce9f8fdd0988392c771f680b) records those local changes. The [typed command result follow-up `bc43437`](https://github.com/countnoobula/chibis-playground/commit/bc43437a0c1b479d9ee8094eeb7e464f18552b2c) updates the demo's command boundary. Review these commits alongside the current local guidance when refreshing the upstream revision.
