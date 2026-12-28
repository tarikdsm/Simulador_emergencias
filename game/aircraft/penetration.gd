# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted
## Time of contact with each wing skin in a recorded crossing. The flight
## model resolves one impulse within a fixed step. Only replay can look ahead
## at that step, so the pilot's live controls never use future information.
const Cut := preload("res://aircraft/wing_cut.gd")
const Flight := preload("res://sim/flight.gd")
const Meteor := preload("res://sim/meteor.gd")
var hole := Vector4.ZERO
var middle_s := 0.
var entry_s := 0.
var exit_s := 0.
var lead_s := 0.
var layers := Vector4.ZERO # transit time, initial ratio, side of entry, growth time
var age := -1.


func reset() -> void:
	hole = Vector4.ZERO
	entry_s = 0.
	exit_s = 0.
	middle_s = 0.
	lead_s = 0.
	layers = Vector4.ZERO
	age = -1.


func sample(f: Flight,m: Meteor,dt: float) -> void:
	reset()
	if m.collision_s<0. or m.diameter<=0. or f.perforation.w<=0.: return
	# Meteor.step advances from the swept meeting point to the end of
	# its step using the post-impact velocity. Recover that small remainder.
	var after := m.position-m.contact
	var remainder := clampf(after.dot(m.velocity)/maxf(.01,m.velocity.length_squared()),0.,dt)
	middle_s = m.collision_s-remainder
	hole = f.perforation
	var p := m.hole_centre
	var q := Vector2(p.x,p.z)
	var upper := Cut.skin(q,1.)
	var lower := Cut.skin(q,-1.)
	var n := m.contact_basis*Flight.Perforation.normal(f,p)
	var incoming := (m.strike_velocity-m.wing_velocity).dot(n)
	var outgoing := (m.velocity-m.wing_velocity).dot(n)
	var side := -1. if incoming>0. else 1.
	var front := absf((upper.y if side>0. else lower.y)-p.y)
	var back := absf((lower.y if side>0. else upper.y)-p.y)
	var before := maxf(12.,absf(incoming))
	var beyond := maxf(12.,absf(outgoing))
	# The leading surface of the stone touches the near skin first.
	# If the radius exceeds the opposite distance, both sheets are
	# already being loaded at the instant the centre crosses the midplane.
	entry_s = middle_s-(front+m.radius)/before
	exit_s = middle_s+(back-m.radius)/(beyond if back>m.radius else before)
	lead_s = m.collision_s-entry_s
	layers = Vector4(maxf(0.,exit_s-entry_s),clampf(m.radius/hole.w,.04,1.),side,
			clampf(2.*m.radius/before,.0005,.006))


func align(time: float,lag: float) -> void:
	age = time-lag-entry_s


func opening() -> bool:
	return hole.w>0. and age>=0. and age<.38
