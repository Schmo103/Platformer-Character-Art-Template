# Platformer-Character-Art-Template

A Godot 4.7 addon for designing procedurally animated 2D platformer characters and playing them in your own games.

Open `project.godot` in the Godot project manager. The **Character** tab at the top of the editor (next to 2D, 3D and Script) is the Character Designer.

## Layout

- `addons/character_designer/`: the addon. Copy this folder into another project's `addons/` folder and enable it under Project Settings > Plugins.
  - `data/`: Resources that describe a character (rig, parts, palette, motion). Saved as readable `.tres` files.
  - `runtime/`: nodes a game uses to play a character. Never depends on editor code.
  - `editor/`: the Character Designer tab. Only loaded inside the Godot editor.
  - `presets/`: starter characters and motion sets.
  - `tests/`: unit tests for the animation math.
- `demo/`: a test level for trying characters out. It runs when you press Play.

## Code rules

- Everything is typed GDScript. Data lives in Godot Resources, never JSON.
- Data and runtime classes use `class_name`. Editor scripts are attached to their scenes and register no global names.
- `gdlint` and `gdformat --check` run on every push (see `.github/workflows/lint.yml`).
