class_name InputBuffer
extends RefCounted
## Rolling input history for one fighter: motion detection, double taps, buffered presses.
## Directions are stored absolute and resolved against the facing recorded for that frame.

const SIZE := 96

var masks := PackedInt32Array()
var faces := PackedInt32Array()
var head := 0
var tick := 0
var press_tick := PackedInt32Array()
var consumed := PackedInt32Array()

func _init() -> void:
	masks.resize(SIZE)
	faces.resize(SIZE)
	press_tick.resize(Inp.COUNT)
	consumed.resize(Inp.COUNT)
	for i in range(SIZE):
		faces[i] = 1
	for i in range(Inp.COUNT):
		press_tick[i] = -9999
		consumed[i] = -9999

func clear() -> void:
	for i in range(SIZE):
		masks[i] = 0
	for i in range(Inp.COUNT):
		press_tick[i] = -9999
		consumed[i] = -9999

func push(mask: int, face: int) -> void:
	var prev := masks[head]
	head = (head + 1) % SIZE
	masks[head] = mask
	faces[head] = face
	for b in range(4, Inp.COUNT):
		var bit := 1 << b
		if (mask & bit) != 0 and (prev & bit) == 0:
			press_tick[b] = tick
	tick += 1

func now() -> int:
	return tick - 1

## True if button bit-index `b` (4..9) was pressed within `win` ticks and not yet consumed.
func pressed(b: int, win: int) -> bool:
	return (now() - press_tick[b]) <= win and consumed[b] < press_tick[b]

## Two buttons pressed within `slack` ticks of each other, both still live in `win`.
func chord(b0: int, b1: int, win: int, slack: int = 3) -> bool:
	if not pressed(b0, win) or not pressed(b1, win):
		return false
	return absi(press_tick[b0] - press_tick[b1]) <= slack

func consume(b: int) -> void:
	consumed[b] = press_tick[b]

## Forget directional history (a motion/dash was just used up).
func clear_dirs() -> void:
	for i in range(SIZE):
		masks[i] = masks[i] & ~15 if i != head else masks[i]

func consume_all() -> void:
	for b in range(4, Inp.COUNT):
		consumed[b] = press_tick[b]

func held(bit: int) -> bool:
	return (masks[head] & bit) != 0

## True if `bit` was held on any of the last `window` recorded frames (including now).
func was_held(bit: int, window: int) -> bool:
	var n := mini(window, SIZE)
	for i in range(n):
		var idx := ((head - i) % SIZE + SIZE) % SIZE
		if (masks[idx] & bit) != 0:
			return true
	return false

## Relative numpad direction `i` frames ago (0 = current). 6 = toward the facing side.
func dir_at(i: int) -> int:
	var idx := ((head - i) % SIZE + SIZE) % SIZE
	var m := masks[idx]
	var fw := Inp.RIGHT if faces[idx] > 0 else Inp.LEFT
	var bk := Inp.LEFT if faces[idx] > 0 else Inp.RIGHT
	var h := 5
	if (m & fw) != 0:
		h = 6
	elif (m & bk) != 0:
		h = 4
	if (m & Inp.DOWN) != 0:
		return h - 3
	if (m & Inp.UP) != 0:
		return h + 3
	return h

static func _accepts(want: int, d: int) -> bool:
	return d == want

## Strict motion match scanning backwards from "now".  The diagonal step (3 / 1) of a motion is
## optional, so 2-6 satisfies 236 and 2-4 satisfies 214.
func motion(seq: PackedInt32Array, window: int) -> bool:
	if seq.size() == 0:
		return true
	var pos := seq.size() - 1
	for i in range(window):
		var d := dir_at(i)
		var want := seq[pos]
		if d == want:
			pos -= 1
		elif (want == 3 or want == 1) and pos > 0 and d == seq[pos - 1]:
			pos -= 2
		if pos < 0:
			return true
	return false

## Double tap of cardinal direction (6 forward / 4 back / 2 down).
func double_tap(dirn: int, window: int = 14) -> bool:
	var stage := 0
	var run0 := 0
	for i in range(window):
		var d := dir_at(i)
		var on := _accepts(dirn, d)
		if stage == 0:
			if on:
				if i > 3:
					return false
				stage = 1
				run0 = 1
		elif stage == 1:
			if on:
				run0 += 1
				if run0 > 9:
					return false
			else:
				stage = 2
		elif stage == 2:
			if on:
				return true
	return false
