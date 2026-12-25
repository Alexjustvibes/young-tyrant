class_name SimUI
extends RefCounted
## What the simulation asks of the screen and the speakers. The simulation never touches nodes itself:
## main.gd hands it an object of this kind that does the drawing and the sound.
## Every method here does nothing, so the simulation can also run headless in tests.

func toast(_text: String) -> void: pass
func play(_kind: String, _pan: float = 0.0, _vol: float = 1.0, _behind: bool = false) -> void: pass
func fx(_kind: String) -> void: pass
func burst(_x: float, _y: float, _h: float, _o: Dictionary = {}) -> void: pass
func ripple(_x: float, _y: float, _r: float) -> void: pass
func hit_dir(_e: Object) -> void: pass
func tell(_e: Object) -> void: pass
func end(_kind: String) -> void: pass
func reveal(_x: float, _y: float, _r: int) -> void: pass
func drop(_e: Object) -> void: pass
func scent(_found: Array, _way: Variant) -> void: pass
func vomit() -> void: pass
func built() -> void: pass
func new_life() -> void: pass
func rumble(_strong: float, _weak: float, _ms: int) -> void: pass
func cue(_e: Object, _vol: float) -> void: pass
func key_name(action: String) -> String: return action
func goal_progress(_id: String, _label: String, _n: int, _need: int, _done: bool) -> void: pass
func dawn(_day_num: int) -> void: pass
