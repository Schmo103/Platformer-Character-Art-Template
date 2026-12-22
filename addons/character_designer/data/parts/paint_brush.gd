@tool
class_name PaintBrush
extends Resource
## A brush or pattern of the designer's Paint tab: a texture, and how it is put on a part.
## Its [member Resource.resource_name] is shown on its button.
##
## Brushes in [code]presets/brushes[/code] and [code]res://characters/brushes[/code] show up
## in the Paint tab. Any picture that is see-through where there is no paint can be one.

## Which of the part's own colors is used when none is picked.
enum Tone { INK, SHADE, LIGHT, BASE, ACCENT }

## What the brush is good for, shown when hovering over its button.
@export var hint: String = ""

## Where the brush leaves paint. For a stroke, left to right runs along the stroke and top to
## bottom across it. See [member PartDetail.texture].
@export var texture: Texture2D

## Off for a brush that is drawn with, on for a pattern that fills an area.
@export var is_pattern: bool = false

## The color used unless another is picked.
@export var tone: Tone = Tone.INK

@export_group("Stroke")
## Width the brush starts with.
@export_range(0.2, 40.0, 0.1, "suffix:px") var size: float = 4.0

## Length of one repeat of the texture, compared to the width of the stroke.
@export_range(0.25, 20.0, 0.05) var repeat: float = 4.0

## How much thinner a lighter touch makes the stroke.
@export_range(0.0, 1.0, 0.01) var pressure_on_width: float = 0.3

## Share of the stroke over which it grows from nothing.
@export_range(0.0, 1.0, 0.01) var taper_start: float = 0.0

## Share of the stroke over which it thins out at the end.
@export_range(0.0, 1.0, 0.01) var taper_end: float = 0.0

## How much the brush runs dry toward the end of a stroke, for a mouse, which can't be
## pressed harder or softer.
@export_range(0.0, 1.0, 0.01) var runs_dry: float = 0.0

@export_group("Pattern")
## How much of the part one repeat of the pattern covers.
@export_range(1.0, 200.0, 0.5, "suffix:px") var pattern_size: float = 24.0

## A second pattern put on top of this one, such as the glints on chain mail.
@export var companion: PaintBrush
