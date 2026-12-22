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
| `PartDetail` | Something painted on a shape, bend or cloth part: a fold, seam, patch, strand of hair or highlight. It moves with the part. |
| `Palette` | Named colors. Parts use color names, so a recolor is just a new palette file. |
| `MotionSet` | Walk and run speeds, an ordered list of motion layers, and the clips every weapon shares (`actions`). |
| `ShieldStyle` / `ShieldHold` | How a shield is carried next to any weapon, and its guard and attacks. |
| `WeaponStyle` / `WeaponHold` | How a kind of weapon is held standing, walking, running and in the air, and the attacks and guard made for it. |
| `ActionClip` / `ActionKey` | A movement with a start and an end: an attack, a roll, a pull-up. |
| `TurnView` | Draws a turn as a body rotating in depth. `MotionSet.turn_time` sets how long it takes. |
| `MotionLayer` | One animation behavior (see below). |
| `KeyPose` | A hand-made pose (bone angles in degrees, foot offsets) that layers blend toward. |
| `PartKit` | A swappable set of parts, like a hairstyle or a head. Parts with the same `group` are swapped together. Kits like tails and wings also bring their own `bones` and the `layers` that move them. |
| `ReferenceImage` | A picture shown in the designer to trace or compare against. Games ignore it. |

## Find your way around the Character tab

| Where | What is there |
| --- | --- |
| Top: **Character** | New, open, save |
| Top: **Mode** | **Edit** holds the character still, **Animate** plays an animation, **Playground** lets you run around |
| Top: **View** | Zoom, show a part alone, bones |
| Left | The list of bones and parts, and the colors |
| Under the preview | **Playback**, and a line that explains the tool in use |
| Right: **Build** | Surprise me, part kits and proportions |
| Right: **Shape** | Reshape and draw parts, and the selected part's color and layer |
| Right: **Paint**, **Ink** | Brushes, eraser and patterns; ink marks |
| Right: **Style** | The art style |
| Right: **Motion** | Every animation, and the motion layers |
| Right: **Reference** | Pictures to work from |

Shape, Paint and Ink switch the mode to Edit when opened, and Motion switches it to Animate.

## Make a character in the ink look

A new character starts from the **Hero** preset: realistic proportions, drawn in the Heavy Ink style. The style's shader does the lighting, so parts only need a flat color and black ink marks.

1. **Build tab:** click pictures of kits to change head, hair, beard, shoulders, torso, arms, legs, belt, cape and weapon. Kits belong to a body: only those drawn for the character's body (`RigDefinition.body`) are offered.
2. **Colors:** pick a **Scheme** to recolor clothes, leather and metal together, or click a material's first swatch. Its light and shade are worked out for you.
3. **Ink tab:** click a part, then add folds, creases, wraps, strands, chain mail, wear or a patch in one click; click again for another variation. Or pick a brush and draw on the part. Without a brush, click a mark to drag it or its points.
4. **Paint tab:** pick a brush and paint on any part. See "Paint and reshape by hand" below.
5. **Shape tab:** select a bone or part, press **Draw part** and draw the outline of a new one. **Other side**, under the list of parts, copies it to the other arm or leg, behind the body and in shadow. The part settings below the tools set its color and layer. **Sink into shadow** hides parts that are hard to draw, like hands. **Lies flat** joins small things like buckles to the part below.
6. **Ink the whole character** (Ink tab) gives every part without marks the ones that suit its material. Use it on characters you drew from scratch, or on the simple Humanoid.
7. **Style tab:** choose another look, or tune this one with its sliders. The character gets its own copy of the style; **Save style** makes it available to others.

`characters/sellsword.tres` was made this way. Your own color schemes are `Palette` files in `res://characters/schemes/`.

## Build a character from reference pictures

1. **Reference tab:** press **Add picture...** or drop images from the FileSystem dock onto the preview. Pictures from outside the project are copied to `res://characters/references/`. The first picture goes behind the character; more go beside it. Change **Place**, **Opacity** and **Size** per picture, and Alt+drag a picture to move it.
2. **Colors:** press **Pick color** and click a picture, or press **Find colors** to list a picture's main colors and click one. Then choose the palette slot it goes into. A slot's `_shade` and `_light` partners (like `skin_shade`) follow along.
3. **Build tab:** put on part kits (heads, hair, torsos, scarf), then drag the proportion sliders: head size, torso, arm and leg length, thickness, shoulder and hip width, hands and feet. The feet stay on the ground. Sliders work by bone name (`head`, `spine`, `arm`, `thigh`, `shin`...), so they also work on your own rigs. Any other edit sets them back to 100% from the new shape. Put kits on before changing proportions, since kits come in at their normal size.
4. **Fine-tune:** open the **Shape tab** and drag shape points over the picture.

## Clothing, capes and cloaks

- **Sleeves and trousers** are `BendPart`s. Each corner point follows the bones nearest to it and blends between them around the joint, so an elbow or knee bends in one smooth piece instead of two shapes overlapping. Draw the points in the rest pose on the upper bone; `bend_softness` sets how round the bend is. The limb keeps its thickness however far it folds. Anything that covers a joint, such as a knee plate, a cuff or the top of a boot, should be a `BendPart` too, with both bones, or it comes off the limb when the joint folds.
- **Capes, cloaks, skirts and coat tails** are `ClothPart`s. Set the pinned edge (`pin_start`, `pin_end`), `hang_direction`, `length` and `hem_width`, or drag the purple handles in Edit mode. `inertia` sets how much the cloth feels the character's movement (1 trails like the scarf); `stiffness` how well it keeps its rest shape; `max_bend` how sharply it may curl and whip.
- **Over the legs:** list the thighs and shins in `collide_with`. Cloth that goes around them, like a coat, robe or skirt, is laid over the legs: it always covers the thighs, swings by itself like a scarf, and can't tangle, whatever the legs do. In a high kick the shin comes out from under it. Cloth on one side of the limbs keeps to that side.
- **Wrapping around the body:** set `front_share` above 0 and run the pinned edge from the front of the body (`pin_start`) to the back. That share of the cloth is drawn over the body at `front_z_index`, the rest behind, so a cloak goes over the shoulders and hangs down the chest. The Cloak kit does this.
- **Fitted garments:** `fitted_rows` keeps the top rows of a cloth glued to its bone, so a long coat can be fitted down to the waist and swing only below. For heavy cloth lower `inertia` and `max_bend` and raise `drag`. See `characters/wanderer.tres` (hooded mantle, long coat, sash, held sword). `waist_width` takes a garment in at the waist, and `hem_cut` gives it a worn or shaped bottom edge.
- Kits to start from: **Back** (cape, cloak), **Waist** (skirt, long coat), **Arms** (long sleeves) and **Legs** (trousers, shorts).

### Making someone unusual

- **Surprise me** (Build tab) makes up a whole character from the part kits, with new colors and a new build. Undo brings the old one back. Turn on **Keep the head when surprised** (or any other group) to try things around a part you like. While something is kept, the build stays as it is.
- Besides clothes and armor there are kits for **heads** that aren't human (wolf, drake, crow, goat, pumpkin, lantern, clockwork), **horns** and crowns, the **face** (masks, war paint, scars, eyepatch, blindfold), **arms** and **legs** of beasts, drakes, stone and clockwork, **wings**, **tails** and a **companion**.
- Wings fold on the ground and beat while the character rises (`WingLayer`). Tails sway and swing (`SwayLayer`, `ChainPhysicsLayer`) and lie down on the ground with their owner. Companions float along (`HoverLayer`). These layers are in the character's `own_layers`, so other characters with the same motion set don't get them.
- In your own kits, set `families` (such as `beast`) so that Surprise me combines them, and `clashes` to the groups that don't go with them, such as `horns` for a helmet.

Make your own kits with **Save as kit**: it saves the character's parts in the chosen group to `res://characters/kits/<group>/`, and they show up next to the built-in kits.

## Paint and reshape by hand

Reshaping tools are in the **Shape tab** and brushes in the **Paint tab**. Each tool has a key, which works after clicking the preview in Edit mode and opens the right tab.

| Tool | Key | What it does |
| --- | --- | --- |
| Select | V | Click a part, drag its points, or drag bones |
| Push | G | Drag the edge of a part to push it around like clay, cloth too |
| Draw part | D | Draw the outline of a new part on the selected bone or part |
| New outline | R | Draw a loop that becomes the part's new shape. Its marks stay |
| Add, Cut | A, X | Draw a loop over the edge of the part to add to it or cut from it. Not for cloth |
| Paint | B | Paint with the brush picked in the Paint tab |
| Erase | E | Rub out paint, patterns and ink on the selected part |
| Show alone | H | Hide the other parts, to reach one behind them |
| Zoom to part, Whole character | F, C | Move the view |

Shift+scroll, or `[` and `]`, changes the size of Paint, Erase and Push. A drawing tablet's pressure is used.

In the **Paint tab**, brushes such as Dry brush, Hatching, Fur and Rope are painted on by dragging. Patterns such as Chain mail, Scales and Wood grain cover the selected part in one click, and come off with another; tick **Only inside a loop I draw** to fill an area. **Auto** lets each brush pick ink, shade or light to suit the part. Paint uses the palette, so it changes color with the character, and it bends and swings with the part.

**New brush from a picture** turns any image into a brush (wide images) or a pattern. Your own are `PaintBrush` files in `res://characters/brushes/`.

A stroke is a `PartDetail` with a `texture`, so everything painted can also be found and changed in the part's `details`. What the eraser took is in `erased`, and what was pushed on cloth is in `ClothPart.reshape`.

## Making a part look painted

`characters/wanderer.tres` uses all of these. They are settings on every `ShapePart`, `BendPart` and `ClothPart`:

- **Light and shadow bands:** `shadow_slot` and `light_slot` paint a crisp band along the shaded and the lit edge, `shadow_size` and `light_size` deep. Use them on top of the soft `shade_slot` fade. Give every material three palette colors, like `coat`, `coat_shade` and `coat_light`, with the shade leaning toward blue or purple instead of black.
- **Brushed outline:** `outline_variation` makes the outline heavier in the shade and thinner in the light. A very dark warm or cool color looks better than black.
- **Details:** each `PartDetail` in `details` is an area (`line_width` 0) or a brush stroke. For a cloth fold, draw a stroke in the shade color from the waist to the hem with `taper_start` 1, and a thinner one in the light color beside it. `dash_length` makes stitches. On cloth the points are shares of the sheet, from (0, 0) at `pin_start` to (1, 1) at the opposite corner of the hem.
- **Cast shadows:** paint a dark, half transparent area where a part lies under another, like a coat under its belt.
- **Far limbs** look best in the shade colors of the near ones.

## Art styles

A style decides how the finished character is drawn: its shadows, ink lines, colors and
grit. Pick one in the designer's **Style** tab, or set `style` on the character. Every style
works with every character: Heavy Ink, Cel, Painted, Pixel and Silhouette come with the addon.

Shadows and lines are worked out by a shader from the whole character, so they follow the
limbs as they move. That changes how to paint parts:

- Paint flat shapes and the folds and marks you care about. Leave out shading and outlines;
  they only show without a style, or when the style keeps them.
- Turn on **Flush** for parts that lie flat on the one below, like eyes, brows and buckles.
  Otherwise they throw a shadow and get their own outline.
- Raise **Hidden In Shadow** on hands, far limbs and anything that looks better hinted at.
- Draw order decides what throws shadows on what: higher `z_index` is closer.
- A style draws at most its **Reach** outside the parts. Raise it if a thick outline or a glow
  gets cut off; keep it small otherwise, since every pixel of that room costs time.

**Customize** gives the character its own copy of the style to change. Save the copy in
`res://characters/styles/` to list it for every character. To write a new shader, copy one from
`runtime/shaders/`, and include `character_layers.gdshaderinc` for the light, shadows and lines.

A styled character is drawn as one picture, so nothing from the scene can be placed between its
parts. Use a `SpritePart` for that.

## How animation works

Each frame, `ProceduralCharacter2D` reads its parent `CharacterBody2D` into a `MotionInput` (velocity, on floor, landed this frame). It starts from an empty `Pose` and runs every enabled layer in the `MotionSet` from top to bottom. Each layer adds bone rotations, offsets, scales or foot targets. Then the pose is applied to the bones.

| Layer | Does |
| --- | --- |
| `IdleBreathLayer` | Breathing, and weight drifting from leg to leg while standing. |
| `GaitCycleLayer` | Walk and run. Plays two `GaitStyle` files (`presets/gaits/walk.tres`, `run.tres`): thigh, knee, foot, arm, hip and torso curves you can edit in the inspector. Driven by distance, so feet do not slide. The Personality sliders change stride, lift, bounce, arm swing and torso. |
| `BodyLeanLayer` | Leans into speed and acceleration with a spring. |
| `AirPoseLayer` | Blends rising, top-of-jump and falling `KeyPose`s by vertical speed. Feet spread wider in a running leap. |
| `SquashStretchLayer` | On landing the knees give and the torso folds, then springs back. Slight stretch in the air. |
| `LegIKLayer` | Two-bone IK so feet reach their targets, with ground rays and slope alignment. Put it after the layers that set foot targets. |
| `ShoulderLayer` | Slides the shoulders along with the arms so they do not turn on a fixed pin. Put it after the layers that turn the arms. |
| `LookAtLayer` | Head and torso turn a little toward `MotionInput.look_target` (`max_follow`, `follow_share`), or along the path of travel. |
| `SpringBonesLayer` | Follow-through on chosen bones (hair, ears, antennae). |
| `ChainPhysicsLayer` | Rope physics for a chain of bones (scarves, capes, tails). |
| `HeldItemLayer` | Points a held item (sword, axe, staff) from its own bone, a child of the hand at the grip: a carry angle each for idle, walk, run and air, the weight of its tip on starts, stops, jumps and landings, and its tip kept off the ground. Draw blades and axe heads with the cutting edge toward -x. The humanoid preset drives a bone named `held_item`. |
| `ShieldLayer` | Carries the shield on the far arm the way the character's `ShieldStyle` says and keeps it upright. Needs a bone named `shield`, which shield kits bring. |
| `WeaponChainLayer` | Swings a heavy weight on a chain from the end of the weapon, as on the flail. Needs the bones of the chain, which the flail kit brings. |
| `WeaponHoldLayer` | Puts the arms, chest and feet the way the character's `WeaponStyle` holds its weapon. |
| `ActionLayer` | Plays the current `ActionClip` on top of everything else. |
| `BlinkLayer` | Random blinks by squashing eye bones. |

Springs everywhere use three settings: **frequency** (how fast), **damping** (below 1 wobbles, 1 settles, above 1 is sluggish) and **response** (above 1 overshoots, below 0 anticipates).

## Weapon holds and action clips

A character's `weapon` is a `WeaponStyle` from `presets/weapons/`. Putting a weapon kit on in the Build tab sets it. Without one, the character fights with the motion set's `bare_hands`.

Clips come from two places: `WeaponStyle.actions` (attacks and guards for that weapon) and `MotionSet.actions` (rolls, climbs, reactions, emotes). Both are shared by every character that uses them.

### Shields

A shield goes with any weapon. Put one on under **Shield** in the Build tab, or set the character's `shield` to `presets/shields/shield.tres`. Its guard then takes the place of the weapon's, two-handed weapons are held in one hand, and the shield goes on the back when both hands are needed, as on a ladder.

- `steadiness` in the `ShieldStyle` is how much the shield stays up while the weapon attacks.
- Clips made for a shield have `moves_shield` on. Their keys tilt the shield with `shield_angle` and turn its front to the viewer with `shield_turn`.

### Weights on a chain

The ball of the flail isn't animated. `WeaponChainLayer` swings it from the haft with real momentum, so new flail clips only need the hand and the haft, and the ball arrives a little later. Set `strike_from` and `strike_to` to when the ball comes around, not the hand. In the layer, `end_weight` is how heavy the ball is and `drag` how soon it calms down.

### The Animations tab

**Motion > Animations** in the designer lists everything the character can do, with its own weapon in hand.

- **See it:** click an animation to play it. Ladders, walls and ledges appear when needed. Pick Walk or Run first to see an attack on the move, or switch the mode to Playground and use it while you run around.
- **Play it back:** the **Playback** bar under the preview pauses, stops, steps and repeats whatever is playing. **Play all** shows every animation that is on.
- **Turn it on or off:** use the ticks, for one animation or a whole group. What is off is gone from the game and from the demo's panel, once you save the character. It is stored in `CharacterDefinition.disabled_actions`.
- **Look closely:** drag along the bar to stop at any moment. Orange is when the blow hits, blue is the part that repeats, and green is when the next animation may start.
- **Tune it:** move the sliders. The first change gives the character its own version (marked "changed", kept in `CharacterDefinition.own_actions`), so other characters keep theirs. **Reset** goes back to the shared one. **Edit poses in Inspector** opens the poses of the character's own version.
- **Fights with** changes how the weapon is held and which attacks come with it.

The tab beside it, **Layers**, has the motion layers behind standing, walking, running and jumping.

### Make a clip

A clip is a list of `ActionKey`s, and the body flows through them without stopping. To make one, or change it for every character, open its `.tres` in the inspector:

- Distances are in hundredths of a leg length, so a clip fits short and tall characters. Angles are in degrees from straight down toward the front: 90 is straight ahead, 180 is up.
- An arm is an angle and a reach, where 100 is a straight arm. The near hand holds the weapon.
- `follow_through` makes the hips lead and the weapon trail, so a blow travels up through the body.
- `travel` moves the whole character. Feet stay where they are on the ground while the body passes over them.
- `takes_off_at` and `lands_at` make the clip a jump. Between them gravity moves the body, so it falls off ledges and lands on slopes, and the poses are timed to the real landing. `flies` is only for climbing, where the character holds on to something.
- A clip with `keeps_hold` lets the far hand go of a two-handed weapon. Set `far_hand_on_weapon` to 1 in its keys to keep it there.
- You don't need to pose anything exactly on the ground. Bodies that go down rest on it as they are drawn, and limbs and weapons that would go into the floor, a slope or a wall give way (`BodyGround`).
- `follows_slope` leans the whole body along with a hill while it is low, as in the slide and the roll. In other clips only the feet follow the hill.
- `next_from` is when a combo may go on. `strike_from` and `strike_to` are when the weapon can hit.
- `loops` repeats the part from `loop_from` to `loop_to` until it is released, like a held guard. A released clip lets go right away. Turn on `finishes_when_released` if it has to play its last poses first, as when climbing off a ladder.
- `works_in_air` lets a clip that moves the legs, such as a roll, start in the air. `floats` also holds the character up meanwhile, as in an air dash. `PlatformerMovement.air_dashes` sets how many of those there are before landing. Other attacks always work in the air.

Weapon edges are drawn toward -x. A cut whose weapon angle grows needs `weapon_roll` 180 to lead with the edge.

Play clips from code:

```gdscript
if Input.is_action_just_pressed("roll"):
	character.play_action_by_id(&"roll")
if Input.is_action_just_released("block"):
	character.release_action()
```

`play_action(clip, direction)` plays a clip toward a side. Set `aim` to 1 or -1 to keep the character facing that side while it walks the other way, or turn on `faces_pointer` in `PlatformerController2D` to face the mouse.

Attacks and guards are aimed at `motion.look_target` while `motion.has_look_target` is true; `faces_pointer` sets both to the mouse. They can go straight up, and straight down in the air. How far they turn is set in `ActionLayer` (Aim), and `aiming` on a clip makes it follow less, or not at all with 0. A clip with `aims_leg`, such as the kick, turns its lifted leg instead of the arms.

Characters with a `WingLayer` hold their fall back while jump is held: see Glide in `PlatformerMovement`, and `glide_beats` in the layer. With your own controller, set `motion.is_gliding`.

`action_started`, `action_struck` and `action_finished` tell your game when a clip starts, hits and ends; `WeaponHitbox2D` finds what it hits. `pause_action(seconds)` holds the pose for a moment when a blow lands. Clips such as rolls move the character: `PlatformerController2D` does this through its `character` property, and your own controller can ask `is_action_moving_body()` and use `plan_action_velocity(delta)` as the body's velocity. For jumps, throw the body when `is_action_jumping()` turns true, let your gravity pull it, and tell `guide_action_flight(seconds)` every frame how long it still has until it lands.

## Use a character in a game

### Set up a new project

1. Copy `addons/character_designer/` into your project's `addons/` folder, and the characters you want from this repository's `characters/` folder into a `characters/` folder of your own. A character is one `.tres` file that only needs the addon.
2. Turn the addon on in **Project > Project Settings > Plugins**.
3. Turn on **Project Settings > Physics > Common > Physics Interpolation**. Characters move on physics frames, and without it they look jittery on fast monitors. After you put a character somewhere else at once, call `reset_physics_interpolation()` on its body and `settle_chains()` on the character.

### Make a player

1. Add a `CharacterBody2D` with a `CollisionShape2D`. Its origin is where the feet are, so move the shape up by half its height.
2. Attach `runtime/controller/platformer_controller_2d.gd` to it for ready-made movement, or write your own.
3. Add a `ProceduralCharacter2D` under it and set `definition` to your character. Characters are about 95 pixels tall; set `scale` for another size.
4. Add a `CombatControls` for attack combos, guard, crouch, slide, roll, dash, kick and throw.
5. Add a `WeaponHitbox2D` and connect its `hit` signal.

Both nodes find the character beside them by themselves. Actions that are missing from the Input Map get default keys when the game starts: A/D, Space, Shift, left click (`attack`), right click (`guard`), middle click or R (`heavy_attack`), Ctrl or C (`crouch`), Q (`roll`), E (`dash`), F (`kick`), G (`throw`), and the usual gamepad buttons. Add an action with the same name in the Input Map to choose your own. `CombatControls.clip_actions` binds more clips.

### Hit something

```gdscript
func _on_weapon_hitbox_2d_hit(target: Node2D, clip: ActionClip, point: Vector2) -> void:
	if target.has_method("take_damage"):
		target.take_damage(10)
```

Set `collision_mask` to the physics layers of your enemies. Each target is reported once per blow. Walls and floors are left out unless `hits_scenery` is on, and so is everything under the attacker's own body. **Debug > Visible Collision Shapes** shows where a blow looks. What a clip hits with and when is in its Strike group (`strikes_with`, `strike_from`, `strike_to`).

### Enemies and your own controller

An enemy is the same without `CombatControls`: call `play_action_by_id(&"sword_cut")` or `play_action(clip)` with a clip from `definition.get_weapon_actions()`. When it is hit, play `flinch`, `stagger`, `knockdown` or `collapse`.

The character reads velocity and floor from its `CharacterBody2D`, so any controller that uses `move_and_slide()` animates by itself. For clips that move the body, such as rolls, use the clip's speed while they last:

```gdscript
if character.is_action_moving_body():
	velocity.x = character.plan_action_velocity(delta).x
```

Set `motion.look_target` and `motion.has_look_target` to make the character look and aim at something, and `aim` to 1 or -1 to keep it facing one side. Ground rays use physics layer 1 by default (`LegIKLayer.ground_mask`).

### Online players and browser games

A remote player's character needs no poses over the network. Send what its body does, and every computer animates it by itself:

| Send | When | Set on the remote character |
| --- | --- | --- |
| Position, velocity, on floor | About 20 times a second | `position` of its body, `motion.set_state(velocity, on_floor, Vector2.UP)` |
| Side it aims at, point it looks at | With the above | `aim`, `motion.look_target`, `motion.has_look_target` |
| Clip id and side (1 or -1) | Once, when `action_started` is emitted | `play_action_by_id(id, side)` |
| End of a held clip, such as a guard | Once | `release_action()` |

That is 20 to 30 bytes per message. The clip's side is `aim`, or `get_facing()` if that is 0. Give the clip as its number in `definition.get_actions()` to save more.

```gdscript
# On the body of a remote player, whose position comes from the network.
func _ready() -> void:
	character.body = null  # Listen to set_state instead of the body.

func _physics_process(_delta: float) -> void:
	position = position.lerp(heard_position, 0.3)
	character.motion.set_state(heard_velocity, heard_on_floor, Vector2.UP)
```

Call `set_state()` every physics frame, also between messages, because it works out landings and take-offs. Decide hits on one computer only: put the `WeaponHitbox2D` on the server's or the attacker's copy.

What keeps a game with many characters fast:

- `rest_unseen` (on by default) leaves out the cloth and drawing of characters nobody can see. Their bones, clips and hits go on. A server without a screen can call `hide()` on every character for the same effect.
- The costly part that is left is hanging cloth. Characters without a cape or long coat take about two thirds of the time.
- Export for the web with the Compatibility renderer, which all art styles work with. Load characters before the match starts: the first one of a kind takes a moment to paint, and the next ones share its paint.

### A smaller export

Games only need `data/`, `runtime/` and the presets their characters use. To leave out the rest, add `addons/character_designer/editor/*, addons/character_designer/presets/kits/*, addons/character_designer/presets/brushes/*` to the export preset's exclude filter.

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

It shows up in the designer's **Add** menu under Motion > Layers. Anything that changes over time goes in the `State` object, because one layer resource can be shared by many characters.

## Folder layout

- `data/`: the Resources above. No editor code.
- `runtime/`: `ProceduralCharacter2D`, poses, solvers and renderers. Used by games; never touches editor code.
- `editor/`: the Character tab. Only loaded in the editor.
- `presets/`: starter characters (`hero/`, `humanoid/`, `critter/`), part kits (`kits/`), weapon holds (`weapons/`), action clips (`actions/`), art styles (`styles/`), paint brushes (`brushes/`) and color schemes (`schemes/`).
