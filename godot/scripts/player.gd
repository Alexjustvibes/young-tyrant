class_name Player
extends RefCounted
## You: where you are, where you look, your body and what you are busy with.

var x := 0.0
var y := 0.0
var yaw := 0.0
var pitch := -0.12
var hp := 100.0
var food := 72.0
var water := 84.0
var sta := 100.0
var growth := 2.0
var grow_to := 2.0
var cond: Dictionary = {}   # condition -> seconds left
var winded := false
var crouch := false
var hidden := false
var resting := false
var sprint := false
var asleep := false
var cause := ""
var eating: Ent = null
var drinking := false
var moving := false
var bob := 0.0
var atk_t := 0.0
var lunge := 0.0
var sniffing := 0.0
var dodge_t := -9.0
var busy: Variant = null    # { t, dur, tick: Callable, done: Callable }
var meat := 0.0
var meat_sp := "edmonto"
var vx := 0.0
var vy := 0.0
var mvx := 0.0
var mvy := 0.0
var prev_yaw := 0.0
var turn_rate := 0.0
var tumble_t := 0.0
var tumble_dir := 1.0
var tumble_cd := 0.0
var nuzzle_t := 0.0
var nuzzle_dur := 1.65
var nuzzle_dir := 1.0
var sleep_t := 0.0
var spd := 0.0
var step_t := 0.0
var push: Variant = null    # { x, y, t }
var drip_t := 0.0
var sick_t := 5.0
var chew_t := 0.0
# so code that handles any fighter can ask the same questions of you as of an animal
var dead := false
var state := ""
var dir := 0.0
