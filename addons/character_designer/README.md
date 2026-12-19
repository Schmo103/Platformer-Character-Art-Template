# Character Designer

Design procedurally animated 2D platformer characters in the Godot editor and play them in your game. Everything is GDScript, and every character is a set of readable `.tres` files.

## Install

1. Copy `addons/character_designer/` into your project's `addons/` folder.
2. Turn it on in **Project > Project Settings > Plugins**.
3. A **Character** tab appears next to 2D, 3D and Script.

## How a character is built

| Resource | What it holds |
| --- | --- |
| `CharacterDefinition` | The whole character: rig, parts, palette and motion set. |
| `RigDefinition` / `BoneDefinition` | The skeleton. Bones point to their parent by name. Positions are in the parent's space, in pixels; +x is the facing direction, +y is down. |
| `ShapePart` / `SpritePart` | What is drawn on a bone: a smooth outlined vector shape, or an image. |
| `Palette` | Named colors. Parts use color names, so a recolor is just a new palette file. |
| `MotionSet` | Walk and run speeds plus an ordered list of motion layers. |
| `MotionLayer` | One animation behavior (see below). |
| `KeyPose` | A hand-made pose (bone angles in degrees, foot offsets) that layers blend toward. |

## How animation works

Each frame, `ProceduralCharacter2D` reads its parent `CharacterBody2D` into a `MotionInput` (velocity, on floor, landed this frame). It starts from an empty `Pose` and runs every enabled layer in the `MotionSet` from top to bottom. Each layer adds bone rotations, offsets, scales or foot targets. Then the pose is applied to the bones.

| Layer | Does |
| --- | --- |
| `IdleBreathLayer` | Chest rises and falls, head nods. |
| `GaitCycleLayer` | Walk and run: foot targets, hip bounce, arm swing. Driven by distance, so feet do not slide. |
| `BodyLeanLayer` | Leans into speed and acceleration with a spring. |
| `AirPoseLayer` | Blends rising and falling `KeyPose`s by vertical speed. |
| `SquashStretchLayer` | Stretch in the air, squash on landing, springy recovery. |
| `LegIKLayer` | Two-bone IK so feet reach their targets, with ground rays and slope alignment. Put it after the layers that set foot targets. |
| `LookAtLayer` | Head tilts toward `MotionInput.look_target`, or along the path of travel. |
| `SpringBonesLayer` | Follow-through on chosen bones (hair, ears, antennae). |
| `ChainPhysicsLayer` | Rope physics for a chain of bones (scarves, capes, tails). |
| `BlinkLayer` | Random blinks by squashing eye bones. |

Springs everywhere use three settings: **frequency** (how fast), **damping** (below 1 wobbles, 1 settles, above 1 is sluggish) and **response** (above 1 overshoots, below 0 anticipates).

## Use a character in a game

1. Add a `ProceduralCharacter2D` as a child of your `CharacterBody2D`, with its origin at the body's feet.
2. Set `definition` to your character `.tres`.
3. Optional: set `motion.look_target` and `motion.has_look_target` from your code to make the character look at something.

Ground rays use physics layer 1 by default (`LegIKLayer.ground_mask`).

## Write your own motion layer

Make a new script anywhere in your project:

```gdscript
@tool
class_name WaveLayer
extends MotionLayer
## Waves an arm while standing still.

@export var arm_bone: StringName = &"upper_arm_front"
@export_range(0.0, 180.0, 0.5, "radians_as_degrees") var swing: float = deg_to_rad(40.0)


class State:
	extends RefCounted
	var time: float = 0.0


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.time += context.delta
	var idle: float = 1.0 - context.move_amount
	pose.add_rotation(arm_bone, -PI * 0.8 * idle * weight + sin(memory.time * 8.0) * swing * idle)
```

It shows up in the designer's **Add** menu under Motion layers. Anything that changes over time goes in the `State` object, because one layer resource can be shared by many characters.

## Folder layout

- `data/`: the Resources above. No editor code.
- `runtime/`: `ProceduralCharacter2D`, poses, solvers and renderers. Used by games; never touches editor code.
- `editor/`: the Character tab. Only loaded in the editor.
- `presets/`: starter characters (`humanoid/`, `critter/`).
- `tests/`: GUT unit tests for the animation math.
