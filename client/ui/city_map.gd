class_name CityMap
extends SubViewport
## The map of the city, drawn once into a picture. The small map in the corner and
## the large one both show that picture.

const HALF := 1000.0 ## metres from the middle to the edge


class Sheet:
	extends Control
	var plan: CityPlan
	var px := 1.0 ## dots a metre

	func _spot(u: float, v: float) -> Vector2:
		return (plan.to_world(u, v) + Vector2(HALF, HALF)) * px

	func _patch(u0: float, v0: float, u1: float, v1: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		var n := maxi(int(maxf(u1 - u0, v1 - v0) / 40.0), 2)
		for k in n:
			out.append(_spot(lerpf(u0, u1, float(k) / n), v0))
		for k in n:
			out.append(_spot(u1, lerpf(v0, v1, float(k) / n)))
		for k in n:
			out.append(_spot(lerpf(u1, u0, float(k) / n), v1))
		for k in n:
			out.append(_spot(u0, lerpf(v1, v0, float(k) / n)))
		return out

	func _draw() -> void:
		var n := CityPlan.LINES
		draw_rect(Rect2(Vector2.ZERO, size), Color("17363d"))
		var u0 := plan.lu[0] - plan.hu[0] - CityPlan.QUAY
		var v1 := plan.lv[n - 1] + plan.hv[n - 1] + CityPlan.QUAY
		draw_colored_polygon(_patch(u0, -1060.0, 1060.0, v1), Color("39493f"))
		for i in n - 1:
			for j in n - 1:
				var col: Color = [Color("4b5558"), Color("4a4c49"), Color("41523f"), Color("4c4a43"), Color("3f6044"), Color("17363d")][plan.district[i * n + j]]
				draw_colored_polygon(_patch(plan.lu[i], plan.lv[j], plan.lu[i + 1], plan.lv[j + 1]), col)
		for o in plan.ob_x.size():
			if plan.ob_kind[o] > CityPlan.OB_SHED:
				continue
			var c := Vector2(plan.ob_x[o], plan.ob_z[o])
			var a := Vector2(plan.ob_c[o], plan.ob_s[o])
			var b := Vector2(-a.y, a.x)
			var pts := PackedVector2Array()
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				pts.append((c + a * q.x * plan.ob_hx[o] + b * q.y * plan.ob_hz[o] + Vector2(HALF, HALF)) * px)
			draw_colored_polygon(pts, Color(0.75, 0.78, 0.74, 0.22))
		for wide in 2: # avenues last, on top
			for i in n:
				for j in n - 1:
					for axis in 2:
						var half := plan.hu[i] if axis == 0 else plan.hv[i]
						if (half == CityPlan.AVENUE) != (wide == 1) or not (plan.has_u(i, j) if axis == 0 else plan.has_v(j, i)):
							continue
						var line := PackedVector2Array()
						for k in 9:
							line.append(_spot(plan.lu[i], lerpf(plan.lv[j], plan.lv[j + 1], k / 8.0)) if axis == 0 else _spot(lerpf(plan.lu[j], plan.lu[j + 1], k / 8.0), plan.lv[i]))
						draw_polyline(line, Color("d9c79a") if wide == 1 else Color("a9b0aa"), half * 1.7 * px, true)


func _init(plan: CityPlan, dots: int) -> void:
	size = Vector2i(dots, dots)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var s := Sheet.new()
	s.plan = plan
	s.px = dots / (HALF * 2.0)
	s.size = size
	add_child(s)
