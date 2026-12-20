# Act I opening

Launch `levels/act_i/opening.tscn` through the sandbox launcher:

```bash
"/Applications/Godot 4.8.app/Contents/MacOS/Godot" --headless --path . \
  --script res://tools/launch.gd -- -- --path . res://levels/act_i/opening.tscn
```

During the drive, drag with the mouse or a finger to look. Keyboard
W/A/S/D and arrow keys also turn the view. Outside, use the shared runner
movement and camera controls or the touch joystick and drag. Press E or
Enter, or tap **Ask to go in**, for each request. Three requests or the
end of the conversation start the photograph. Press R or use **Replay**
after entering the house to restart the whole opening.

The photograph lens and, when rendering, the captured frame remain on the
opening node for the later look back. The doorway handoff restores runner
input. This scene stops inside the hall; lunch and the later return to the
photograph belong to subsequent scenes. The opening does not change the
Atlas default or write a save.
