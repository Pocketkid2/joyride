class_name InputCmd
extends RefCounted
## One tick of what a player wants. The client predicts with it and the server
## simulates with it, so both must see the very same values: call quantize()
## before using a freshly made one. Police and test players make them too.

const JUMP := 1 ## the handbrake in a car
const SPRINT := 2 ## and the jets of a car that has any, see JetDrive
const FIRE := 4
const AIM := 8
const RELOAD := 16
const USE := 32 ## get in, get out
const TAKE := 64 ## pick cargo up, put it down
const HORN := 128
const PICK := 256 ## this bit and the three above it, as a number: which weapon to take in hand, plus one
const PICK_ANY := PICK * 15
const LIGHTS := 4096 ## headlights on or off
const NOBODY := 8192 ## never sent: there is nobody at the controls, so the engine stops
const LEAP := 16384 ## in a car with jets: up, and once there over
const SNEAK := 32768 ## stays down for as long as they sneak

const WIRE_SIZE := 19

var seq := 0
var buttons := 0
var move_x := 0 ## to the right of `yaw`, -127..127. In a car, the wheel; in a plane, the rudder
var move_y := 0 ## ahead, -127..127. In a car, the pedals; in a plane, more or less throttle
var lean := 0 ## in a car that is in the air, or a plane: the nose goes down, -127..127. In a car `move_x` rolls it then
var roll := 0 ## in a plane or a helicopter: to the right, -127..127
var yaw := 0.0
var pitch := 0.0
## Which server tick the client was drawing others at. For lag compensation.
var render_tick := 0.0


## The same moment for somebody whose hands are full: they only look about, and say what
## they want in them next. A car stands with its handbrake on until its driver has sat down.
func idle(drives: bool) -> InputCmd:
	var c := InputCmd.new()
	c.seq = seq
	c.yaw = yaw
	c.pitch = pitch
	c.render_tick = render_tick
	c.buttons = (JUMP if drives else 0) | buttons & PICK_ANY
	return c


## Which weapon to take in hand, or -1.
func pick() -> int:
	return (buttons & PICK_ANY) / PICK - 1


func write(w: StreamPeerBuffer) -> void:
	w.put_u16(buttons)
	w.put_8(move_x)
	w.put_8(move_y)
	w.put_8(lean)
	w.put_8(roll)
	w.put_float(yaw)
	w.put_float(pitch)
	var whole := int(render_tick)
	w.put_u32(whole)
	w.put_u8(int((render_tick - whole) * 256.0) & 0xFF)


static func read(r: StreamPeerBuffer, p_seq: int) -> InputCmd:
	var c := InputCmd.new()
	c.seq = p_seq
	c.buttons = r.get_u16() & ~NOBODY
	c.move_x = maxi(r.get_8(), -127)
	c.move_y = maxi(r.get_8(), -127)
	c.lean = maxi(r.get_8(), -127)
	c.roll = maxi(r.get_8(), -127)
	c.yaw = r.get_float()
	c.pitch = r.get_float()
	var whole := r.get_u32()
	c.render_tick = whole + r.get_u8() / 256.0
	if not (absf(c.yaw) < 3.2 and absf(c.pitch) < 1.51): # not a number is neither
		c.yaw = 0.0
		c.pitch = 0.0
	return c


func quantize() -> void:
	var f := PackedFloat32Array([wrapf(yaw, -PI, PI), clampf(pitch, -1.5, 1.5)])
	yaw = f[0]
	pitch = f[1]
	move_x = clampi(move_x, -127, 127)
	move_y = clampi(move_y, -127, 127)
	lean = clampi(lean, -127, 127)
	roll = clampi(roll, -127, 127)
	render_tick = floorf(maxf(render_tick, 0.0) * 256.0) / 256.0
