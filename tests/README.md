# Test runner

Run tests from the project root with the installed Godot executable. The runner
gives each test a disposable user folder.

```sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tests/run_all.gd -- --diagnostics
godot --headless --path . --script res://tests/run_all.gd -- --all
```

The default run covers release checks. The diagnostics group contains animation
and pose measurements for focused review. Run it when changing the relevant
rig, animation or movement presentation. Use `--all` to include both groups.

Use `--list` to inspect any selection. Explicit `--only <test>` and
`--filter <text>` can select diagnostics as well. Choose one selection option
at a time. Arguments after a second `--` are passed to the selected test.

The diagnostic paths live in [run_all.json](run_all.json). Each path must
refer to a discoverable test and may appear only once. Keep gameplay and
ownership checks in the default suite.
