# Test runner

Run tests from the project root with the installed Godot executable. The runner
gives each test a disposable user folder.

~~~sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tests/run_all.gd -- --diagnostics
godot --headless --path . --script res://tests/run_all.gd -- --lan
godot --headless --path . --script res://tests/run_all.gd -- --addons
godot --headless --path . --script res://tests/run_all.gd -- --all
~~~

The default run includes game tests and the tests for changed first-party
addons and their dependents. It compares the working tree, index and commits
against the merge base with `origin/main`. Supply `--base <commit-sha>` to
compare against a known ancestor, such as the previous release commit. Missing
Git history, an unsafe comparison or changes to shared engine or runner inputs
cause all addon tests to run. A clean checkout at the comparison base runs
game tests alone. Update the dependency declarations in [run_all.json](run_all.json)
when addon dependencies change.

`--addons` runs all addon tests alone. `--all` includes game tests, addon
tests, animation diagnostics and LAN tests. The `--diagnostics` group contains animation
and pose measurements for focused review. Run it when changing the relevant
rig, animation or movement presentation.

`--lan` runs the opt-in LAN scenarios, including paired host and guest tests.
These tests enable the session developer permission explicitly. Normal runs
keep LAN disabled. Use `--all` to include LAN, or `--only` and `--filter` for
a specific LAN test.

Use `--list` to inspect any selection. Explicit `--only <test>` and
`--filter <text>` can select diagnostics, LAN and addon tests regardless of changes.
Choose one selection option at a time. Arguments after a second `--` are
passed to the selected test.

Diagnostic paths in [run_all.json](run_all.json) must refer to discoverable
tests and appear only once. Keep gameplay and ownership checks in the default
suite.

The selection regression checks run with Python and the installed Godot
executable in disposable Git repositories. Set `GODOT` if Godot is not on PATH.

~~~sh
python3 tools/ci/test_addon_selection.py
~~~
