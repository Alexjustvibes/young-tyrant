class_name Ent
extends RefCounted
## One animal, carcass or member of your family. Ported from the plain objects of sim.js:
## every field any part of the simulation reads or writes is declared here, with the value
## JavaScript's "undefined" behaved like.

var id := 0
var sp := ""
var swimmer := false
var S: Dictionary = {}   # its species entry, cached: looked up constantly
var stride := 0.0
var x := 0.0
var y := 0.0
var dir := 0.0
var scale := 1.0
var state := "wander"
var tx := 0.0
var ty := 0.0
var wait := 0.0
var calm := 0.0
var flee_t := 0.0
var fuse := 0.0
var mood := 0.0
var nerve := 1.0
var hunger_t := 0.0
var moving := false
var running := false
var creep := false
var hp := 1.0
var max_hp := 1.0
var dead := false
var hidden := false

# groups, families and roles
var g := 0                 # herd or pack id, 0 alone
var leader := false
var calf := false
var tag := ""              # mother, sibling, mate, chick, male, female
var col := ""
var milky := false
var home: Variant = null   # Vector2 or null
var raid := false
var slot := 0
var food := 60.0
var water := 70.0
var off: Variant = null    # Vector2: where it walks relative to its leader
var slow := false

# fighting
var target: Variant = null # null, "player" or an Ent
var after := ""
var mv: Variant = null     # the move under way: Dictionary
var next_mv := 0.0
var post: Variant = null   # Vector2 where the fight started
var fight_end := 0.0
var lost := 0.0
var stuck := 0.0
var legs := 0.0
var zig := 0.0
var beaten := false
var alert_t := 0.0
var hurt_t := 0.0
var bleed_t := 0.0
var stun := 0.0
var hop := 0.0
var hop_v := 0.0
var jump: Variant = null
var strike_t := 0.0
var tramp_t := 0.0
var stare_t := 0.0
var swat_t := 0.0
var stalking := false

# attention and moods
var head_t := 0.0
var numb := 0.0
var noise_t := 0.0
var pt := 0.0
var seek: Variant = null
var search_t := 0.0
var scav_t := 0.0
var to: Variant = null
var meal: Ent = null
var eat_t := 0.0
var stalk_end := 0.0
var seen_t := 0.0
var scented := false
var search := 0.0
var cold := 0.0
var con_t := 0.0
var away := 0.0
var con_max := 0.0
var sway := 0.0
var court: Ent = null
var call_t := 3.0
var interest := 0.0
var rival := 0.0
var met := false
var woo_tier := 0

# family life
var job := ""
var doing := ""
var do_t := 0.0
var act := ""
var nip: Variant = null
var nip_t := 0.0
var dpt: Variant = null
var dwell := 0.0
var pact := ""
var pal: Ent = null
var prey: Ent = null
var hunt_end := 0.0      # your mother: when she gives up on it
var chase := 0.0
var roam: Variant = null
var roam_t := 0.0
var scan_t := 0.0
var job_t := 0.0
var fpt: Variant = null
var next_job := ""
var carrying := false
var retr_t := 0.0
var home_t := 0.0
var begged := false
var fed_t := 0.0
var tired_t := 0.0
var nuz_t := 0.0
var cuddle := 0.0
var nuzzle_start := -99.0
var dig_t := 0.0
var nature := ""           # sibling personality: "bold", "gentle", "little"
var bond := 0.0
var escort_t := 0.0
var stalk_play_t := 0.0
var share_thanks := false
var follow_go := false
var follow_pause := 0.0

# carcasses
var born := 0.0
var meat := 0.0
var max_meat := 0.0
var label := ""
var of: Dictionary = {}
var known := false

# bookkeeping for the simulation and the view
var steps: Array[Vector3] = []   # footprints: x, y and the time it was made
var acc := 0.0
var step_t := 0.0
var cue_t := 0.0
var view: Node3D = null
var ap := PackedFloat32Array()   # its pose, eased toward what it is doing
var rig: RefCounted = null        # the view's moving parts (Models.Rig)
var depth := -0.75
var fall_t := -1.0
var voice_t := -99.0   # when it last called out: its mouth opens
var roar_t := -99.0
