class_name SimRandom
extends RefCounted

var _own: RandomNumberGenerator = null


## The global generator must not be used from two threads at once, so a simulator with its own thread needs its own.
func use_own_generator() -> void:
	_own = RandomNumberGenerator.new()
	_own.randomize()


func unit() -> float:
	return randf() if _own == null else _own.randf()


func between(from: float, to: float) -> float:
	return randf_range(from, to) if _own == null else _own.randf_range(from, to)
