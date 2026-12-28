class_name LaneRoute
extends RefCounted
## The quickest way for somebody who drives with the traffic: from lane to lane, by the turns
## that each of them allows. It is looked for a little at a time, since the whole city takes
## longer than the server has between two ticks.

const TURNS: Array[float] = [1.0, 4.0, 6.0, 60.0] ## seconds: straight on, right, left, back

var done := false
var found := false
var lanes: Array[RoadGraph.Lane] = [] ## all of them, from the first to the last
var _graph: RoadGraph
var _to: RoadGraph.Lane
var _by := {} ## lane -> the way across that led there, null for the first
var _cost := {}
var _later: Array[Array] = [] ## the lanes to go on from, by the seconds it takes to get there
var _at := 0
var _ways := {} ## lane -> the way across at its end


func _init(graph: RoadGraph, from: RoadGraph.Lane, to: RoadGraph.Lane) -> void:
	_graph = graph
	_to = to
	_by[from] = null
	_cost[from] = 0.0
	_put(from, 0.0)


func _put(l: RoadGraph.Lane, cost: float) -> void:
	var k := int(cost)
	while _later.size() <= k:
		_later.append([])
	_later[k].append(l)


## Goes on looking, at so many lanes. True once it is done.
func look(many := 60) -> bool:
	while not done and many > 0:
		if _at >= _later.size():
			done = true
		elif _later[_at].is_empty():
			_at += 1
		else:
			var l: RoadGraph.Lane = _later[_at].pop_back()
			many -= 1
			if int(_cost[l]) < _at: # there was a quicker way
				continue
			if l == _to:
				_trace()
				done = true
				break
			var here: float = _cost[l] + l.length / l.limit
			for w in _graph.next_of(l):
				var next: RoadGraph.Lane = w.next[0]
				var cost: float = here + TURNS[w.turn]
				if cost < _cost.get(next, INF):
					_cost[next] = cost
					_by[next] = w
					_put(next, cost)
	return done


func _trace() -> void:
	found = true
	var l := _to
	while l != null:
		lanes.append(l)
		var w: RoadGraph.Lane = _by[l]
		if w != null:
			_ways[w.source] = w
		l = w.source if w != null else null
	lanes.reverse()


## The way across at the end of that lane, or null if this does not lead along there.
func after(l: RoadGraph.Lane) -> RoadGraph.Lane:
	return _ways.get(l)
