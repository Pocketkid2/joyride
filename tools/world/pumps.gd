extends SceneTree
## Every gas station needs its pumps, the roof over them and the sign with the prices. Where a
## bridge or a neighbor is in the way bake.gd leaves them out: this puts them a little further
## to one side, as far as there is room. Runs after bake.gd.

const Patch := preload("res://tools/world/patch.gd")
const PUMPS := 16.0 ## metres in front of the store
const ROOM := 1.0


func _init() -> void:
	var isl := Island.get_it()
	var patch := Patch.new(isl)
	for r in isl.rooms_of(Rooms.PETROL):
		var o := isl.room_ob[r]
		var at := Vector2(isl.ob_x[o], isl.ob_z[o])
		var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
		var out := Vector2(ax.y, -ax.x) # to the street
		var y := isl.room_y[r] - Rooms.STEP_UP
		if not _has(isl, at, Island.OB_CANOPY, 30.0, -1):
			var found := false
			for k in 41:
				var by := (k + 1) / 2 * 0.5 * (1.0 if k % 2 == 1 else -1.0)
				var p := at + out * PUMPS + ax * by
				if found or not patch.fits(p, 8.5, 4.8, ax, ROOM, y):
					continue
				found = true
				patch.add(Island.OB_CANOPY, p, 8.5, 4.8, ax, y + 4.6, y + 5.5, isl.ob_look[o])
				for s: float in [-5.0, 5.0]:
					patch.add(Island.OB_LEG, p + ax * s, 0.9, 0.35, ax, y - 0.5, y + 4.6, 1)
				print("Gas station at %.0f, %.0f: pumps %.1f m to the side" % [at.x, at.y, by])
			if not found:
				print("Gas station at %.0f, %.0f: no room for pumps" % [at.x, at.y])
		if not _has(isl, at, Island.OB_SIGN, 45.0, Rooms.PETROL):
			var found := false
			for back: float in [25.4, 24.4, 23.4, 22.4]:
				for by: float in [-17.0, 17.0, -15.0, 15.0, -13.0, 13.0, -11.0, 11.0]:
					var p := at + out * back + ax * by
					if found or not patch.fits(p, 0.6, 1.9, ax, 0.4, y):
						continue
					found = true
					patch.add(Island.OB_SIGN, p, 0.22, 0.22, ax, y - 0.4, y + 8.0, isl.ob_look[o])
					print("Gas station at %.0f, %.0f: a sign" % [at.x, at.y])
			if not found:
				print("Gas station at %.0f, %.0f: no room for a sign" % [at.x, at.y])
	patch.save()
	quit()


static func _has(isl: Island, at: Vector2, kind: int, reach: float, style: int) -> bool:
	for o in isl.ob_x.size():
		if isl.ob_kind[o] == kind and (style < 0 or isl.ob_look[o] & 15 == style) and at.distance_to(Vector2(isl.ob_x[o], isl.ob_z[o])) < reach:
			return true
	return false
