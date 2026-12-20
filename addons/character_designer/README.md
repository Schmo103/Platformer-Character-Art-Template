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
| `BendPart` | A shape that bends smoothly across joints: sleeves, trouser legs, boots. Drawn on its first bone; `bend_bones` lists the bones further down the limb. |
| `ClothPart` | A sheet of cloth whose columns swing like scarf ropes: capes, cloaks, skirts, coat tails. Pinned along an edge of a bone, it swings and trails with the character, and can wrap over the front of the body. |
| `Palette` | Named colors. Parts use color names, so a recolor is just a new palette file. |
| `MotionSet` | Walk and run speeds plus an ordered list of motion layers. |
| `MotionLayer` | One animation behavior (see below). |
| `KeyPose` | A hand-made pose (bone angles in degrees, foot offsets) that layers blend toward. |
| `PartKit` | A swappable set of parts, like a hairstyle or a head. Parts with the same `group` are swapped together. |
| `ReferenceImage` | A picture shown in the designer to trace or compare against. Games ignore it. |

## Build a character from reference pictures

1. **Reference tab:** press **Add picture...** or drop images from the FileSystem dock onto the preview. Pictures from outside the project are copied to `res://characters/references/`. The first picture goes behind the character; more go beside it. Change **Place**, **Opacity** and **Size** per picture, and Alt+drag a picture to move it.
2. **Colors:** press **Pick color** and click a picture, or press **Find colors** to list a picture's main colors and click one. Then choose the palette slot it goes into. A slot's `_shade` partner (like `skin_shade`) follows along so the shading keeps its look.
3. **Build tab:** put on part kits (heads, hair, torsos, scarf), then drag the proportion sliders: head size, torso, arm and leg length, thickness. The feet stay on the ground. Sliders work by bone name (`head`, `spine`, `arm`, `thigh`, `shin`...), so they also work on your own rigs. Any other edit sets them back to 100% from the new shape. Put kits on before changing proportions, since kits come in at their normal size.
4. **Fine-tune:** tick **Edit** and drag shape points over the picture.

## Clothing, capes and cloaks

- **Sleeves and trousers** are `BendPart`s. Each corner point follows the bones nearest to it and blends between them around the joint, so an elbow or knee bends in one smooth piece instead of two shapes overlapping. Draw the points in the rest pose on the upper bone; `bend_softness` sets how round the bend is.
- **Capes, cloaks, skirts and coat tails** are `ClothPart`s. Set the pinned edge (`pin_start`, `pin_end`), `hang_direction`, `length` and `hem_width`, or drag the purple handles in Edit mode. `inertia` sets how much the cloth feels the character's movement (1 trails like the scarf); `stiffness` how well it keeps its rest shape; `max_bend` how sharply it may curl and whip.
- **No clipping:** list limbs in `collide_with`. Each column of the cloth then stays in front of all of those limbs or behind all of them, on the side it hangs for most of them at rest, so a coat's front stays ahead of both legs and its back behind both, even as the legs swap places mid-stride. Sides are measured across the character, so a knee that swings up drapes the cloth over it instead of flinging it. Columns that hang over a limb at rest are left free. Limb thickness is measured from the shapes drawn on each bone.
- **Wrapping around the body:** set `front_share` above 0 and run the pinned edge from the front of the body (`pin_start`) to the back. That share of the cloth is drawn over the body at `front_z_index`, the rest behind, so a cloak goes over the shoulders and hangs down the chest. The Cloak kit does this.
- **Fitted garments:** `fitted_rows` keeps the top rows of a cloth glued to its bone, so a long coat can be fitted down to the waist and swing only below. For heavy cloth lower `inertia` and `max_bend` and raise `drag`. See `characters/wanderer.tres` (hooded mantle, long coat, hat, held sword).
- Kits to start from: **Back** (cape, cloak), **Waist** (skirt, long coat), **Arms** (long sleeves) and **Legs** (trousers, shorts).

Make your own kits with **Save as kit**: it saves the character's parts in the chosen group to `res://characters/kits/<group>/`, and they show up next to the built-in kits.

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
| `HeldItemLayer` | Swings a held item (sword, staff, lantern) on its own bone, a child of the hand at the grip: it keeps its own carry angle per idle, walk, run and air, sways with a spring and keeps its tip off the ground. The humanoid preset drives a bone named `held_item`. |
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
- `presets/`: starter characters (`humanoid/`, `critter/`) and part kits (`kits/`).
- `tests/`: GUT unit tests for the animation math.
