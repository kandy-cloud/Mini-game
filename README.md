# Memory Maze Escape

Minimal Godot 2D memory game built with GDScript.

## Scene structure

```text
Main.tscn
Main (Node2D)
|- HUD (CanvasLayer)
|  |- LevelLabel
|  |- TimerLabel
|  |- MessageLabel
```

All gameplay, rendering, maze generation, state handling, and mobile swipe input live in `Main.gd`.

## Run

1. Open Godot latest stable.
2. Import this folder as a project.
3. Open `Main.tscn` if needed.
4. Press Play.

## Controls

- Desktop: Arrow keys or `WASD`
- Mobile: Swipe in a direction
