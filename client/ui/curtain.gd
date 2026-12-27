class_name Curtain
extends Control
## What one sees while there is nothing to see yet: what is being done, and a bar that
## moves so that nobody thinks it hangs. The same face while a server is looked for and
## while the island is made, so that nothing jumps from one to the other.

var says := "Loading …"
var below := "" ## smaller, under it


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.INK)
	var mid := size * 0.5
	draw_string(font, Vector2(0, mid.y), says, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, UiKit.PAPER)
	var long := 220.0
	var bar := Rect2(mid.x - long * 0.5, mid.y + 24.0, long, 3.0)
	draw_rect(bar, Color(UiKit.PAPER, 0.12))
	var at := fmod(Time.get_ticks_msec() * 0.0009, 1.0) * (long + 70.0) - 70.0
	var from := clampf(at, 0.0, long)
	draw_rect(Rect2(bar.position.x + from, bar.position.y, clampf(at + 70.0, 0.0, long) - from, bar.size.y), UiKit.AMBER)
	if below != "":
		draw_string(font, Vector2(0, mid.y + 62.0), below, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, UiKit.MUTED)
