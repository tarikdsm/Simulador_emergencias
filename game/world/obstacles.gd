extends RefCounted
## Static XZ grid. Positions and distances are in metres, rotations in radians.
## Add scenery during world construction, then query it independently of render LOD.

const EPSILON := 0.00001

class Obstacle:
	var center: Vector3
	var half: Vector3
	var yaw: float
	var rounding: float
	var kind: StringName
	var lo: Vector3
	var hi: Vector3
	var first_cell: Vector2i

class Cell:
	var obstacles: Array[Obstacle] = []
	var bottom := INF
	var top := -INF

var _cells: Dictionary[Vector2i, Cell] = {}
# A forest has many more trunks than buildings. Keep each trunk in just one
# cell and expand lookups by the largest trunk radius. Each packed record is
# [x, centre_y, z, half_height, radius], after the cell's bottom/top header.
# A float64 radius avoids moving the first contact along a tangent segment.
var _trees: Dictionary[Vector2i, PackedFloat64Array] = {}
var _tree_margin := Vector3.ZERO
var _inverse_cell_size: float
var _bottom := INF
var _top := -INF


func _init(cell_size: float = 12.0) -> void:
	_inverse_cell_size = 1.0 / maxf(cell_size, 1.0)


func add_box(center: Vector3, size: Vector3, yaw: float, kind: StringName) -> void:
	var obstacle := Obstacle.new()
	obstacle.center = center
	obstacle.half = size.abs() * 0.5
	obstacle.yaw = yaw
	obstacle.kind = kind
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var h := obstacle.half
	_insert(obstacle, Vector3(c * h.x + s * h.z, h.y, s * h.x + c * h.z))


## The trunk is a vertical capsule with rounded ends, contained in the given height.
func add_tree(base: Vector3, height: float, radius: float) -> void:
	if height <= 0.0 or radius <= 0.0:
		return
	var half_height := height * 0.5
	radius = minf(radius, half_height)
	if radius > _tree_margin.x:
		_tree_margin = Vector3(radius, 0.0, radius)
	var key := _cell(base)
	var top := base.y + height
	# Most cells hold a single trunk. Pack its bounds and record together.
	if not _trees.has(key):
		_trees[key] = PackedFloat64Array([
			base.y, top, base.x, base.y + half_height, base.z, half_height, radius
		])
	else:
		var trees := _trees[key]
		trees[0] = minf(trees[0], base.y)
		trees[1] = maxf(trees[1], top)
		trees.append_array(PackedFloat64Array([base.x, base.y + half_height, base.z, half_height, radius]))
		_trees[key] = trees
	_bottom = minf(_bottom, base.y)
	_top = maxf(_top, top)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x * _inverse_cell_size), floori(p.z * _inverse_cell_size))


func _insert(obstacle: Obstacle, extent: Vector3) -> void:
	obstacle.lo = obstacle.center - extent
	obstacle.hi = obstacle.center + extent
	_bottom = minf(_bottom, obstacle.lo.y)
	_top = maxf(_top, obstacle.hi.y)
	var first := _cell(obstacle.lo)
	var last := _cell(obstacle.hi)
	obstacle.first_cell = first
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			var cell: Cell = _cells.get(key)
			if cell == null:
				cell = Cell.new()
				_cells[key] = cell
			cell.obstacles.append(obstacle)
			cell.bottom = minf(cell.bottom, obstacle.lo.y)
			cell.top = maxf(cell.top, obstacle.hi.y)


## Conservative check for an entire aircraft. A false result skips its probes.
## True indicates only a possible overlap and must be followed by sweep().
func may_hit(a: Vector3, b: Vector3, radius: float) -> bool:
	var margin := maxf(0.0, radius) + EPSILON
	var bottom := minf(a.y, b.y) - margin
	var top := maxf(a.y, b.y) + margin
	if bottom > _top or top < _bottom:
		return false
	var padding := _tree_margin + Vector3.ONE * margin
	var first := _cell(a.min(b) - padding)
	var last := _cell(a.max(b) + padding)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			var cell: Cell = _cells.get(key)
			if cell != null and bottom <= cell.top and top >= cell.bottom:
				return true
			if _trees.has(key):
				var trees := _trees[key]
				if bottom <= trees[1] and top >= trees[0]:
					return true
	return false


## Earliest contact of a sphere moving from a to b. A hit returns t in [0, 1],
## a point on the obstacle (not the sphere centre), an outward normal and kind.
## Starting overlaps return t = 0, including zero-length probes.
## An upward box face also supplies its XZ footprint and yaw for debris support.
func sweep(a: Vector3, b: Vector3, radius: float) -> Dictionary:
	radius = maxf(radius, 0.0)
	# The grid is conservative across float32 world coordinates and float64 radii.
	var margin := radius + EPSILON
	if minf(a.y, b.y) - margin > _top or maxf(a.y, b.y) + margin < _bottom:
		return {}
	var lo := a.min(b) - Vector3.ONE * margin
	var hi := a.max(b) + Vector3.ONE * margin
	var first := _cell(lo - _tree_margin)
	var last := _cell(hi + _tree_margin)
	var best := INF
	var hit: Obstacle
	var motion := b - a
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if _trees.has(key):
				var trees := _trees[key]
				if lo.y <= trees[1] and hi.y >= trees[0]:
					for j in range(2, trees.size(), 5):
						var r := trees[j + 4]
						if (lo.x > trees[j] + r or hi.x < trees[j] - r
								or lo.z > trees[j + 2] + r or hi.z < trees[j + 2] - r):
							continue
						var center := Vector3(trees[j], trees[j + 1], trees[j + 2])
						var half := Vector3.UP * (trees[j + 3] - r)
						var t := _contact_time(a - center, motion, half, radius + r)
						if t < best:
							best = t
							hit = Obstacle.new()
							hit.center = center
							hit.half = half
							hit.rounding = r
							hit.kind = &"tree"
			var cell: Cell = _cells.get(key)
			if cell == null or lo.y > cell.top or hi.y < cell.bottom:
				continue
			for obstacle in cell.obstacles:
				if (lo.x > obstacle.hi.x or hi.x < obstacle.lo.x
						or lo.z > obstacle.hi.z or hi.z < obstacle.lo.z
						or lo.y > obstacle.hi.y or hi.y < obstacle.lo.y):
					continue
				# Only visit the first cell shared by both AABBs. Queries stay read-only.
				if first != last and key != first.max(obstacle.first_cell):
					continue
				var start := a - obstacle.center
				var local_motion := motion
				if obstacle.yaw != 0.0:
					start = start.rotated(Vector3.UP, -obstacle.yaw)
					local_motion = motion.rotated(Vector3.UP, -obstacle.yaw)
				var t := _contact_time(start, local_motion, obstacle.half, radius + obstacle.rounding)
				if t < best:
					best = t
					hit = obstacle
	if hit == null:
		return {}
	return _contact(hit, a, motion, best)


## First intersect the inflated slabs. Near edges, the exact squared distance
## to the box is piecewise quadratic, with breaks at the six original planes.
## A segment-shaped box plus a radius covers the tree capsule with the same math.
static func _contact_time(p: Vector3, d: Vector3, h: Vector3, r: float) -> float:
	var enter := 0.0
	var leave := 1.0
	for i in 3:
		var e := h[i] + r
		if d[i] == 0.0:
			if absf(p[i]) > e:
				return INF
			continue
		var t0 := (-e - p[i]) / d[i]
		var t1 := (e - p[i]) / d[i]
		enter = maxf(enter, minf(t0, t1))
		leave = minf(leave, maxf(t0, t1))
		if enter > leave:
			return INF
	var at_entry := p + enter * d
	if r == 0.0 or at_entry.distance_squared_to(at_entry.clamp(-h, h)) <= (r + EPSILON) ** 2:
		return enter

	var breaks: Array[float] = [enter, leave]
	for i in 3:
		if d[i] == 0.0:
			continue
		var t0 := (-h[i] - p[i]) / d[i]
		var t1 := (h[i] - p[i]) / d[i]
		if t0 > enter and t0 < leave:
			breaks.append(t0)
		if t1 != t0 and t1 > enter and t1 < leave:
			breaks.append(t1)
	breaks.sort()
	for k in range(1, breaks.size()):
		var left := breaks[k - 1]
		var right := breaks[k]
		var mid := p + d * ((left + right) * 0.5)
		var offset := Vector3.ZERO
		var speed := Vector3.ZERO
		for i in 3:
			if absf(mid[i]) > h[i]:
				offset[i] = p[i] - signf(mid[i]) * h[i]
				speed[i] = d[i]
		var speed_sq := speed.length_squared()
		if speed_sq == 0.0:
			if offset.length_squared() <= r * r:
				return left
			continue
		var closest := -offset.dot(speed) / speed_sq
		var chord_sq := r * r - (offset + speed * closest).length_squared()
		if chord_sq < -EPSILON * r:
			continue
		var half_duration := sqrt(maxf(0.0, chord_sq) / speed_sq)
		if closest + half_duration >= left and closest - half_duration <= right:
			return maxf(left, closest - half_duration)
	return INF


static func _contact(hit: Obstacle, a: Vector3, delta: Vector3, t: float) -> Dictionary:
	var rotation := Basis(Vector3.UP, hit.yaw)
	var local := (a - hit.center + delta * t) * rotation
	var point := local.clamp(-hit.half, hit.half)
	var normal := local - point
	if normal.length_squared() > EPSILON * EPSILON:
		normal = normal.normalized()
	else:
		# Rays and penetrations need a deterministic face even at the exact centre.
		var axis := (hit.half - local.abs()).min_axis_index()
		var side := signf(local[axis])
		if side == 0.0:
			side = -1.0 if (delta * rotation)[axis] > 0.0 else 1.0
		normal = Vector3.ZERO
		normal[axis] = side
		point[axis] = side * hit.half[axis]
	var result := {
		"t": t,
		"kind": hit.kind,
		"position": hit.center + rotation * (point + normal * hit.rounding),
		"normal": rotation * normal,
	}
	if hit.rounding == 0. and normal.y >= 1. - EPSILON:
		result.top = Vector4(hit.center.x, hit.center.z, hit.half.x, hit.half.z)
		result.yaw = hit.yaw
	return result
