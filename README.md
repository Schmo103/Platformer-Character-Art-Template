# Platformer-Character-Art-Template

A Godot 4.7 addon for designing procedurally animated 2D platformer characters and playing them in your own games.

Open `project.godot` in the Godot project manager. See [the addon guide](addons/character_designer/README.md) for how characters and animation work and how to write your own motion layer. The **Character** tab at the top of the editor (next to 2D, 3D and Script) is the Character Designer.

## Layout

- `addons/character_designer/`: the addon. Copy this folder into another project's `addons/` folder and enable it under Project Settings > Plugins.
  - `data/`: Resources that describe a character (rig, parts, palette, motion). Saved as readable `.tres` files.
  - `runtime/`: nodes a game uses to play a character. Never depends on editor code.
  - `editor/`: the Character Designer tab. Only loaded inside the Godot editor.
  - `presets/`: starter characters and motion sets.
  - `tests/`: unit tests for the animation math.
- `addons/gut/`: the GUT unit test addon (third party, unchanged).
- `characters/`: save your own characters here. The demo level picks them up automatically.
- `demo/`: a test level with slopes. Press Tab (or 1 to 9) while playing to switch characters; set the starting character on the Demo node in the Inspector. Press Play, then use A/D or the arrow keys to move, Shift to run and Space to jump. The character faces the mouse, its head and torso follow it a little, and attacks and guards are aimed up or down at it. Left click attacks, middle click or R is a heavy attack, and holding right click guards for as long as you hold it. With a shield, clicking while you guard hits with the shield instead, and while you run forward (Shift) it becomes a shield rush. Characters with wings fall slowly while you hold Space. Q rolls, E dashes (or steps back while you walk backward), holding Ctrl or C crouches (or slides while running), F kicks and G throws. Attacks, rolls and dashes also work in the air, with one dash per jump. Gamepads work too. Change any of these in Project > Project Settings > Input Map. The animation panel on the side plays every clip of the character: click one, or press Play all. P hides the panel, and T shows the character in the next art style.

## The Character Designer tab

- **New from preset** starts a copy of a starter character. **Open** loads a saved one. **Save** writes `.tres` files.
- **Rig and parts** (left): click a bone, part, the palette or the rig to edit it in Godot's Inspector.
- **Preview** (center): scroll to zoom, right-drag to pan. The **Playback** bar under it pauses, steps and slows down. The line below that explains the tool in use.
- **Mode** (top): *Animate* plays the animation picked in the Motion tab. *Playground* lets you drive the character over slopes and steps: click the preview, then arrows to move, Shift to run, Space to jump. *Edit* holds the rest pose so you can drag bone pivots (circles) and tips (squares). Click a shape in the preview, or pick it in the tree (this turns Edit on), to drag its points and change its colors in the Inspector; Ctrl+click adds a point, Shift+click removes one. Every drag can be undone.
- **Colors** (bottom left): click a swatch to change a palette color, or type a name and press Add for a new color slot.
- **Tabs** (right): one per kind of work, each with its own tools: Build, Shape, Paint, Ink, Style, Motion, Reference.
- **Motion > Layers** (right): tick to turn a layer on or off, select it to tune it, and add, remove or reorder layers. These changes can be undone.

## Using a character in your game

1. Add a `ProceduralCharacter2D` node as a child of your `CharacterBody2D`.
2. Set its `definition` to a character, such as `presets/humanoid/humanoid.tres`.
3. Make sure the feet sit at the body's bottom edge. The character reads the body's velocity and floor state on its own.

Starter presets: `presets/humanoid/` (a person with a scarf) and `presets/critter/` (a round creature with springy antennae).

Animation comes from the character's `MotionSet`: a list of layers (idle breath, gait cycle, body lean, leg IK) run top to bottom each frame. Every setting is in the Inspector with a description.

## Code rules

- Everything is typed GDScript. Data lives in Godot Resources, never JSON.
- Data and runtime classes use `class_name`. Editor scripts are attached to their scenes and register no global names.
- `gdlint`, `gdformat --check` and the GUT tests run on every push (see `.github/workflows/checks.yml`).
- Run the tests locally from the GUT panel at the bottom of the editor, with `res://addons/character_designer/tests` as the test folder.
