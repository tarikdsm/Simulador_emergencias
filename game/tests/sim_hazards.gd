# SPDX-License-Identifier: GPL-3.0-only
extends SceneTree
## Ensaios sem cena de vento local, granizo, superposição e custo por passo.

const Flight := preload("res://sim/flight.gd")
const Region := preload("res://world/region.gd")
const Hazards := preload("res://sim/hazards.gd")
const HZ := 120
const DT := 1.0 / HZ

var region := Region.new()
var options := OS.get_cmdline_user_args()
var checks := 0
var failures := 0


func _init() -> void:
	_field()
	var neutral := _profile(&"hail", false)
	var compensation := _profile(&"hail", true)
	_check(absf(compensation.x) < 5.0 and absf(compensation.x) < absf(neutral.x), "light correction reduces departure")
	var low := _profile(&"microburst", false)
	var high := _profile(&"microburst", true)
	_check(high.y > low.y + 70.0, "positive power response")
	_lifetime()
	_surfaces()
	_overlap()
	if options.has("perf"):
		_performance()
	print("HAZARDS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or checks < 190 else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 14:
			printerr("FAIL ", label)


func _scenario(hail: bool, weather := 0) -> Flight:
	region.clock = 0.0
	region.weather = weather
	region.wind_offset = Vector3.ZERO
	region.hazards.reset()
	var f := Flight.new(region)
	if hail:
		f.reset(Vector3(0.0, region.ground(0.0, 3650.0) + 330.0, 3650.0), 84.0, 0.0, 400.0)
	else:
		f.reset(Vector3(0.0, region.ground(0.0, 3250.0) + 205.0, 3250.0), 78.0, 0.0, 450.0)
	return f


func _step(f: Flight, command: Dictionary) -> void:
	region.clock += DT
	region.hazards.step(f, DT)
	f.step(DT, command)


func _profile(fault: StringName, corrected: bool) -> Vector3:
	var h := region.hazards
	var hail := fault == &"hail"
	var f := _scenario(hail)
	var cmd := {}
	var initial := f.throttle
	var head := 0.0
	var tail := 0.0
	var down := 0.0
	var max_ias := 0.0
	var min_ias := 999.0
	var sink := 0.0
	var min_h := INF
	var bank := 0.0
	var first_hail := -1.0
	var max_cue := 0.0
	var head_at := 0
	var tail_at := 0
	var down_at := 0
	for tick in 55 * HZ:
		if tick == 5 * HZ:
			_check(h.launch(f, fault), "initial launch")
			_check(not h.launch(f, fault), "no duplicate")
		if corrected and hail:
			cmd.roll = 0.018 * smoothstep(11.0, 16.0, f.time_s)
		elif corrected:
			if tick >= 12 * HZ and tick <= 41 * HZ:
				cmd.throttle = minf(1.0, f.throttle + 0.4 * DT)
			elif tick > 41 * HZ:
				cmd.throttle = maxf(initial, f.throttle - 0.4 * DT)
		_step(f, cmd)
		if h.hail_hits > 0 and first_hail < 0.0:
			first_hail = h.hail_last_s
		max_cue = maxf(max_cue, h.hail if hail else h.microburst)
		if f.wind.z > head: head_at = tick
		if f.wind.z < tail: tail_at = tick
		if f.wind.y < down: down_at = tick
		head = maxf(head, f.wind.z)
		tail = minf(tail, f.wind.z)
		down = minf(down, f.wind.y)
		max_ias = maxf(max_ias, f.ias_kt)
		min_ias = minf(min_ias, f.ias_kt)
		sink = minf(sink, f.vsi_fpm)
		min_h = minf(min_h, f.agl_m)
		bank = maxf(bank, absf(f.bank_deg))
		if options.has("trace") and tick % (2 * HZ) == 0:
			print("t=%5.1f x=%6.1f y=%6.1f z=%7.2f agl=%6.1f vsi=%7.1f kt=%5.1f thr=%.2f wind=%s h=%.2f n=%d" %
					[f.time_s, f.position.x, f.position.y, f.position.z, f.agl_m, f.vsi_fpm, f.ias_kt,
					f.throttle, f.wind, h.hail, h.hail_hits])
		if f.touchdowns > 0 or f.crashed:
			break
	print("PROFILE %s corrected=%s head=%.3f tail=%.3f down=%.3f min_ias=%.2f max_ias=%.2f sink=%.1f min_agl=%.1f bank=%.2f pos=%s" %
			[fault, corrected, head, tail, down, min_ias, max_ias, sink, min_h, bank, f.position])
	_check(max_cue > 0.3 and max_cue <= 1.0, "local cue")
	_check(not f.crashed and not f.detached.values().has(true), "controllable")
	if hail:
		print("HAIL hits=%d E=%.2f J=%.2f left=%.4f right=%.4f panel=%.4f marks=%d/%d/%d" %
				[h.hail_hits, h.hail_energy_j, h.hail_impulse_ns, h.hail_left, h.hail_right, h.hail_panel,
				h.hail_dents_l.size(), h.hail_dents_r.size(), h.hail_glass.size()])
		_check(h.hail_hits >= 55 and h.hail_hits <= 175 and first_hail > 5.0, "finite hail encounter")
		_check(h.hail_energy_j > 200.0 and h.hail_impulse_ns > 10.0, "positive work and impulse")
		_check(h.hail_left > h.hail_right and h.hail_left < 0.14, "asymmetric dents")
		_check(absf(h.hail_left - f.damage.wing_l) < 1e-5 and absf(h.hail_right - f.damage.wing_r) < 1e-5,
				"damage applied once")
		_check(h.hail_panel > 0.1 and h.hail_panel < 0.82, "windshield deterioration")
		_check(h.hail_recent.size() == 6 and h.hail_glass.size() == 5, "bounded mark history")
		_check(h.hail_dents_l.size() <= 14 and h.hail_dents_r.size() <= 14, "bounded wing marks")
		for marks in [h.hail_dents_l, h.hail_dents_r, h.hail_glass]:
			for point in marks:
				_check(point.is_finite() and point.w > 0.0 and point.w <= 1.0, "normalized severity")
		for i in range(1, h.hail_recent.size()):
			_check(h.hail_recent[i].w >= h.hail_recent[i - 1].w, "ordered impact times")
		_check(h.hail == 0.0 and h.hail_hit == 0.0 and h.hail_strength == 0.0, "quiet after passage")
		_check(h.hail_last_s > first_hail and h.hail_last_s < 24.0, "flight leaves the curtain")
		if not corrected:
			_check(bank > 2.0 and bank < 4.0 and f.position.x < -125.0, "unattended bank")
			_drag(f)
	else:
		_check(head_at < down_at and down_at < tail_at, "headwind before sink and tailwind")
		_check(head > 3.0 and tail < -4.0 and down < -3.5, "wind reversal")
		if not corrected:
			_check(min_h < 15.0 and sink < -1250.0, "loss of clearance")
		else:
			_check(min_h > 70.0 and min_ias > 65.0, "power recovers clearance")
	return f.position


func _drag(f: Flight) -> void:
	# As duas avaliações mantêm posição, incidência, comandos e flexão.
	f._aero.evaluate(f)
	var left := f._aero.left_reaction
	var right := f._aero.right_reaction
	var moment := f._aero.moment
	var damage := f.damage.duplicate()
	f.damage.wing_l = 0.0
	f.damage.wing_r = 0.0
	f._aero.evaluate(f)
	var left_delta := left - f._aero.left_reaction
	var right_delta := right - f._aero.right_reaction
	var aero_moment := moment - f._aero.moment
	f.damage = damage
	f._aero.evaluate(f)
	_check(left_delta.z > right_delta.z and right_delta.z > 0.0, "asymmetric drag")
	_check(left_delta.y < right_delta.y and right_delta.y < 0.0, "asymmetric loss of lift")
	_check(aero_moment.z > 100.0 and aero_moment.y > 15.0, "downward roll and yaw to the left")
	print("DENTS delta_left_N=%s delta_right_N=%s moment_Nm=%s" % [left_delta, right_delta, aero_moment])


func _field() -> void:
	var h := region.hazards
	for preset in 3:
		region.weather = preset
		for p in [Vector3.ZERO, Vector3(-1500, 25, -3300), Vector3(89, 234, 1125)]:
			_check(region.wind(p) == region.ambient_wind(p), "original wind unchanged")
	var f := _scenario(false)
	_check(not h.can_trigger(&"fog") and not h.launch(f, &"wrong"), "unknown id")
	_check(h.launch(f, &"microburst"), "wind launch")
	_check(h.microburst_wind == Vector3.ZERO and h.microburst_strength == 0.0, "zero startup")
	h.microburst_strength = 1.0
	h.microburst_center = Vector3.ZERO
	var r := Hazards.BURST_RADIUS
	var peak := h.wind_at(Vector3(r, 48.0, 0), 0.0)
	var surface := h.wind_at(Vector3(r, 1.25, 0), 0.0)
	var sink := h.wind_at(Vector3.UP * 305.0, 0.0)
	var upper := h.wind_at(Vector3(r, 1200.0, 0), 0.0)
	_check(h.wind_at(Vector3(r, 0, 0), 0.0) == Vector3.ZERO, "no penetration at surface")
	_check(peak.x > 7.0 and peak.x < 11.0 and surface.x > 1.5 and peak.x > surface.x, "ground gradient")
	_check(sink.y < -8.5 and sink.x == 0.0 and sink.z == 0.0, "descending core")
	_check(upper.x < 0.0, "return inflow")
	_check(h.wind_at(Vector3(r * 3.0, 48.0, 0), 0.0).length() < 1.0, "radial attenuation")
	_check(h.wind_at(Vector3(0, 48.0, -r), 0.0).z == -peak.x, "axisymmetry")
	var worst := 0.0
	for y in [5.0, 20.0, 60.0, 150.0, 300.0, 850.0]:
		for x in [0.0, 55.0, 150.0, 340.0, 490.0, 880.0, 1500.0]:
			var p := Vector3(x, y, x * 0.33)
			var divergence := 0.0
			for i in 3:
				var delta := Vector3.ZERO
				delta[i] = 0.25
				divergence += 2.0 * (h.wind_at(p + delta, 0.0)[i] - h.wind_at(p - delta, 0.0)[i])
			worst = maxf(worst, absf(divergence))
	_check(worst < 0.000025, "volume balance")
	print("FIELD max_jet=%.4f taxi=%.4f down=%.4f max_div=%.8f" % [peak.x, surface.x, sink.y, worst])


func _lifetime() -> void:
	var h := region.hazards
	var f := _scenario(false)
	region.wind_offset = Vector3(2.38, 0.0, -1.70)
	f.position = Vector3(14350.0, 340.0, 15110.0)
	f._read_state()
	_check(h.launch(f, &"microburst") and h.launch(f, &"hail"), "both events")
	var start := h.microburst_center
	var center := h.hail_center
	var last := 0.0
	var highest_delta := 0.0
	for i in 125 * HZ:
		h.step(f, DT)
		f.time_s += DT
		highest_delta = maxf(highest_delta, absf(last - h.microburst_strength))
		last = h.microburst_strength
		if i == 34 * HZ - 1:
			_check(h.can_trigger(&"hail") and not h.can_trigger(&"microburst"), "independent lifetime")
			_check(Vector2(h.hail_center.x, h.hail_center.z).distance_to(Vector2(center.x, center.z)
					+ Vector2(2.38, -1.70) * 34.0) < 0.003, "hail drift")
			_check(h.launch(f, &"hail"), "hail repetition")
	_check(highest_delta < 0.0011, "smooth birth")
	_check(h.can_trigger(&"microburst") and h.microburst_wind == Vector3.ZERO, "end of burst")
	_check(Vector2(h.microburst_center.x, h.microburst_center.z).distance_to(Vector2(start.x, start.z)
			+ Vector2(2.38, -1.70) * 125.0) < 0.003, "wind drift")
	_check(h.launch(f, &"microburst"), "wind repetition")
	h.reset()
	_check(h.hail_hits == 0 and h.hail_recent.is_empty() and h.hail_glass.is_empty(), "clean reset")


func _surfaces() -> void:
	for afloat in [false, true]:
		var h := region.hazards
		var f := _scenario(false)
		var start := Vector3.ZERO
		if afloat:
			start = Vector3(-1510.0, Region.WATER + 0.32, -3260.0)
			_check(region.surface(start.x, start.z) == &"water", "lake surface")
			f.reset(start, 30.0, 0.0, 0.0, 0, 0.0)
			f.velocity = Vector3.ZERO
			f.basis = Basis.IDENTITY
			f._read_state()
		else:
			f.reset(start)
		_check(h.launch(f, &"microburst") and h.launch(f, &"hail"), "stationary launch")
		var max_wind := 0.0
		for i in 35 * HZ:
			_step(f, {"brake": 1.0, "throttle": 0.0})
			max_wind = maxf(max_wind, f.wind.length())
		var offset := Vector2(f.position.x - start.x, f.position.z - start.z)
		print("SURFACE water=%s wind=%.3f hits=%d left=%.5f right=%.5f panel=%.3f movement=%.3f" %
				[afloat, max_wind, h.hail_hits, h.hail_left, h.hail_right, h.hail_panel, offset.length()])
		_check(f.in_water == afloat and not f.crashed, "afloat or stationary")
		_check(max_wind > 0.25 and max_wind < 5.0, "local surface wind")
		_check(h.hail_hits > 20 and h.hail_left + h.hail_right > 0.0, "falling ice at rest")
		_check(offset.length() < 5.0 and absf(f.bank_deg) < 8.0, "stationary stability")
		if afloat:
			_check(h.wind_at(Vector3(-1510.0, Region.WATER, -3260.0), Region.WATER) == Vector3.ZERO,
					"lake blocks downward air")
			f.position.y = Region.WATER - 3.0
			f._read_state()
			var prior := h.hail_hits
			for i in 20:
				h._pellet(f, &"wing_l", false, 1.0, -15.0)
			_check(h.hail_hits == prior, "submerged surface protected")


func _trial() -> PackedByteArray:
	var h := region.hazards
	var f := _scenario(true, 2)
	_check(h.launch(f, &"microburst") and h.launch(f, &"hail"), "storm superposition")
	var impact := f.meteor_hit(Flight.METEOR_CENTER, Vector3(0.0, -92.0, 45.0), 5.0, 0.0702)
	_check(not impact.is_empty(), "meteor and hail")
	var first: float = f.damage.wing_l
	var peak := 0.0
	for i in 19 * HZ:
		_step(f, {"throttle": 0.56, "roll": 0.045})
		peak = maxf(peak, h.microburst)
		if i % HZ == 0:
			var local := h.wind_at(f.position, region.ground(f.position.x, f.position.z))
			_check(f.wind == region.ambient_wind(f.position) + local, "superposed wind")
	_check(peak > 0.1 and h.hail_hits > 10 and region.weather == 2, "simultaneous activity")
	_check(f.perforation.w == 0.25 and f.damage.wing_l > first and not f.crashed, "retained hole and ice")
	return var_to_bytes([f.position, f.velocity, f.omega, f.basis, f.damage, f.flex, f.hail_asymmetry,
			h.hail_hits, h.hail_dents_l, h.hail_dents_r, h.hail_glass, h.hail_recent, h.hail_panel,
			h.hail_left, h.hail_right, h.hail_energy_j, h.hail_impulse_ns, h._seed, h._until,
			h.microburst, h.microburst_center, h.microburst_wind, h.hail_center])


func _overlap() -> void:
	var first := _trial()
	var second := _trial()
	_check(first == second, "repeatable state across reset")


func _performance() -> void:
	var clean := PackedFloat64Array()
	var both := PackedFloat64Array()
	for pair in range(-1, 6):
		for order in 2:
			var active := (pair + order) % 2 == 0
			var f := _scenario(true)
			var h := region.hazards
			if active:
				h.launch(f, &"hail")
				h.launch(f, &"microburst")
			var data := both if active else clean
			var cmd := {"throttle": 0.3}
			for i in 10 * HZ:
				var t := Time.get_ticks_usec()
				_step(f, cmd)
				var cost := Time.get_ticks_usec() - t
				if pair >= 0:
					data.append(cost)
			_check(f.position.is_finite() and f.agl_m > 160.0 and not f.crashed, "performance fixture")
			_check(active == (h.hail_hits > 10 and h.microburst > 0.02), "events measured")
	clean.sort()
	both.sort()
	print("HAZARDS_PERF n=%d clean_p50=%.0f clean_p95=%.0f clean_p99=%.0f both_p50=%.0f both_p95=%.0f both_p99=%.0f" %
			[both.size(), clean[3600], clean[6840], clean[7128], both[3600], both[6840], both[7128]])
