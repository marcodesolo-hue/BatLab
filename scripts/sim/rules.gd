extends RefCounted
## Scoring: points to 11, win by 2, serve changes every 2 points
## (every point once both players have 10), sudden death at 15-15.
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")

const PLAYER := -1   # the -z side
const OPP := 1       # the +z side

var points := {PLAYER: 0, OPP: 0}
var first_server := PLAYER


func reset(first: int = PLAYER) -> void:
	points = {PLAYER: 0, OPP: 0}
	first_server = first


func add_point(side: int) -> void:
	points[side] += 1


func total() -> int:
	return points[PLAYER] + points[OPP]


## Who serves the next point.
func server() -> int:
	var t := total()
	var deuce_total: int = 2 * (T.POINTS_TO_WIN - 1)
	var turn := 0
	if t < deuce_total:
		@warning_ignore("integer_division")
		turn = t / T.SERVES_PER_TURN
	else:
		@warning_ignore("integer_division")
		turn = deuce_total / T.SERVES_PER_TURN + (t - deuce_total)
	return first_server if turn % 2 == 0 else -first_server


## True when the score is level so high that the next point wins.
func sudden_death() -> bool:
	return T.SUDDEN_DEATH_AT > 0 and points[PLAYER] == points[OPP] and points[PLAYER] >= T.SUDDEN_DEATH_AT


func _wins(mine: int, theirs: int) -> bool:
	if mine < T.POINTS_TO_WIN:
		return false
	if mine - theirs >= T.WIN_MARGIN:
		return true
	return T.SUDDEN_DEATH_AT > 0 and mine > T.SUDDEN_DEATH_AT and mine > theirs


func is_over() -> bool:
	return _wins(points[PLAYER], points[OPP]) or _wins(points[OPP], points[PLAYER])


## Would this side win the match by taking the next point?
func match_point(side: int) -> bool:
	return not is_over() and _wins(points[side] + 1, points[-side])


## PLAYER or OPP once the match is over, otherwise 0.
func winner() -> int:
	if not is_over():
		return 0
	return PLAYER if points[PLAYER] > points[OPP] else OPP
