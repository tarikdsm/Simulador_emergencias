extends SceneTree
## Inject Godot events into an isolated session. No physical gamepad input is required.

const Game = preload("res://main.gd")
const Cases = preload("res://play/cases.gd")
const Sortie = preload("res://play/sortie.gd")
const STEP := 1.0/120.
const PAD := 7

var app: Game
var failures := 0
var checks := 0


func check(condition: bool, title: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ",title)


func _init() -> void:
	if not "--test" in OS.get_cmdline_user_args():
		printerr("Use -- --test")
		quit(2)
		return
	_run.call_deferred()


func _button(id: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = PAD
	ev.button_index = id
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func tap(id: JoyButton) -> void:
	_button(id,true)
	_button(id,false)


func motion(id: JoyAxis,value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = PAD
	ev.axis = id
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func keyboard(id: Key,down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = id
	ev.physical_keycode = id
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func samples(ticks: int) -> void:
	for i in ticks: app._physics_process(STEP)


func _run() -> void:
	app = Game.new()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.pilot.pad = PAD
	check(app.menu.screen=="home","main screen")
	check(app.pilot.assisted and not app.camera.cockpit,"accessible default")
	# Simulate a held confirm when entering the cockpit, release before braking.
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="free" and app.menu.cursor==9,"free flight ready")
	_button(JOY_BUTTON_A,true)
	samples(3)
	check(app.menu.screen=="flight" and app.pilot.command.brake==0.,"ignore launch press")
	_button(JOY_BUTTON_A,false)
	samples(1)
	motion(JOY_AXIS_TRIGGER_RIGHT,.6)
	samples(120)
	check(absf(app.pilot.command.throttle-.24)<.005,"R2 proportional power")
	motion(JOY_AXIS_TRIGGER_RIGHT,0.)
	samples(96)
	check(absf(app.pilot.command.throttle-.24)<.005,"throttle holds on release")
	motion(JOY_AXIS_TRIGGER_LEFT,.5)
	samples(60)
	check(absf(app.pilot.command.throttle-.14)<.005,"L2 reduces power")
	motion(JOY_AXIS_TRIGGER_LEFT,0.)
	for shoulder in [JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_SHOULDER]:
		_button(shoulder,true)
		samples(44)
		var sign_expected := 1 if shoulder==JOY_BUTTON_RIGHT_SHOULDER else -1
		check(app.pilot.pedal*sign_expected>.96,"rudder direction")
		_button(shoulder,false)
		samples(30)
	motion(JOY_AXIS_LEFT_X,.03)
	motion(JOY_AXIS_LEFT_Y,-.03)
	samples(4)
	check(app.pilot.command.pitch==0. and app.pilot.command.roll==0.,"dead zone")
	motion(JOY_AXIS_LEFT_Y,.95)
	samples(5)
	check(app.pilot.command.pitch>.89,"pull for nose up")
	motion(JOY_AXIS_LEFT_Y,0.)
	motion(JOY_AXIS_LEFT_X,-.98)
	samples(2)
	check(app.pilot.command.roll<-.94,"left roll")
	motion(JOY_AXIS_LEFT_X,0.)
	motion(JOY_AXIS_RIGHT_X,.67)
	samples(1)
	app._process(.1)
	check(app.camera.look.x<-.05,"orbit")
	tap(JOY_BUTTON_RIGHT_STICK)
	check(app.camera.look==Vector2.ZERO,"R3 resets view")
	motion(JOY_AXIS_RIGHT_X,0.)
	for i in 5: tap(JOY_BUTTON_X)
	check(app.pilot.command.flaps==30,"flap limit")
	tap(JOY_BUTTON_B)
	check(app.pilot.command.flaps==20,"flaps retract one notch")
	_button(JOY_BUTTON_A,true)
	samples(1)
	check(app.pilot.command.brake==1.,"brakes")
	_button(JOY_BUTTON_A,false)
	tap(JOY_BUTTON_Y)
	check(app.camera.cockpit,"pilot view")
	tap(JOY_BUTTON_LEFT_STICK)
	check(not app.cfg.hud,"HUD hide")
	for b in [JOY_BUTTON_BACK,JOY_BUTTON_TOUCHPAD]:
		var t := app.sortie.elapsed
		tap(b)
		app._process(.03)
		check(app.controls.overlay == (&"map" if b==JOY_BUTTON_BACK else &"help"),"optional view")
		samples(60)
		check(is_equal_approx(app.sortie.elapsed,t+.5),"no auto-pause")
		tap(b)
	tap(JOY_BUTTON_DPAD_UP)
	check(app.pilot.command.pump,"auxiliary pump")
	tap(JOY_BUTTON_DPAD_RIGHT)
	tap(JOY_BUTTON_DPAD_UP)
	check(not app.pilot.command.fuel,"fuel cut")
	tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_DPAD_RIGHT)
	tap(JOY_BUTTON_DPAD_UP)
	check(app.sortie.f.failures.has(&"partial"),"inject failure")
	tap(JOY_BUTTON_START)
	var elapsed := app.sortie.elapsed
	samples(120)
	check(app.sortie.elapsed==elapsed and app.menu.screen=="pause","pause only when requested")
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="flight" and app.controls.overlay==&"map","pause to map")
	app.home()
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="missions","mission menu")
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(app.sortie.mission==3 and app.menu.screen=="flight","start engine loss")
	samples(625)
	check(not app.sortie.f.engine_running and app.sortie.f.failures.has(&"engine"),"scripted engine loss")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(app.controls.overlay!=&"faults","manual failures limited to free mode")
	app.home()
	keyboard(KEY_ENTER,true)
	keyboard(KEY_ENTER,false)
	keyboard(KEY_F5,true)
	keyboard(KEY_F5,false)
	check(app.menu.screen=="flight","keyboard navigation")
	keyboard(KEY_W,true)
	samples(300)
	keyboard(KEY_W,false)
	check(app.pilot.command.throttle>.995,"keyboard throttle")
	keyboard(KEY_DOWN,true)
	samples(39)
	keyboard(KEY_DOWN,false)
	check(app.pilot.command.pitch>.97,"keyboard pitch")
	_test_custom_faults()
	_test_case_editor()
	_test_reports()
	_test_cold_start()
	_test_assistance()
	print("PILOT checks=",checks," failures=",failures)
	quit(1 if failures else 0)


func _test_custom_faults() -> void:
	app.home()
	tap(JOY_BUTTON_A)
	for i in app.menu.CONFIG.size():
		if app.menu.cursor == app.menu.CONFIG.find("Pane programada"): break
		tap(JOY_BUTTON_DPAD_UP)
	for i in Sortie.FAULTS.size():
		tap(JOY_BUTTON_DPAD_RIGHT)
		check(app.sortie.custom_failure == i, "scheduled fault %s" % Sortie.FAULTS[i])
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(app.sortie.custom_failure == -1, "no scheduled fault after the last entry")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(app.sortie.custom_failure == Sortie.FAULTS.size() - 1, "last scheduled fault from none")
	tap(JOY_BUTTON_DPAD_RIGHT)


func _open_library() -> void:
	app.home()
	for i in app.menu.HOME.find("Cenários"): tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="cases","incident library")


func _test_case_editor() -> void:
	_open_library()
	for i in Cases.REPORTS.size(): tap(JOY_BUTTON_DPAD_DOWN)
	for slot in Cases.SLOT_COUNT:
		if slot: tap(JOY_BUTTON_DPAD_DOWN)
		tap(JOY_BUTTON_A)
		check(app.menu.screen=="editor" and app.menu.editor.slot==slot,"editor slot %d" % (slot+1))
		tap(JOY_BUTTON_B)
		check(app.menu.screen=="cases" and app.menu.cursor==Cases.REPORTS.size()+slot,"back to slot")
	for i in Cases.SLOT_COUNT-1: tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="editor","scenario editor")
	var library := app.sortie.cases
	library.write_enabled = true
	library.directory = "user://qa_"+str(Time.get_ticks_usec())
	tap(JOY_BUTTON_DPAD_RIGHT)
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_DPAD_RIGHT)
	for i in 6: tap(JOY_BUTTON_DPAD_DOWN)
	var initial := library.choices.find(StringName(app.menu.editor.draft.events[0][1]))
	for i in library.choices.size()+1:
		var expected := wrapi(initial+i+1,-1,library.choices.size())
		tap(JOY_BUTTON_DPAD_RIGHT)
		var selected: String = app.menu.editor.draft.events[0][1]
		check(selected == ("" if expected<0 else String(library.choices[expected])),"event selector " + selected)
	tap(JOY_BUTTON_DPAD_RIGHT)
	tap(JOY_BUTTON_START)
	check(app.sortie.mission==Sortie.CASE and app.menu.screen=="flight","custom flight")
	check(app.sortie.score_key()=="case-0" and not library.touch_and_go,"custom slot independent of reports")
	var fresh := Cases.new(Sortie.FAULTS)
	fresh.directory = library.directory
	fresh.load_slots()
	check(not fresh.slots[0].is_empty(),"file persisted")
	var plan := fresh.edit(0)
	check(plan.origin==1 and plan.height==425 and plan.events[0][1]=="pump","saved fields")
	samples(970)
	check(app.sortie.f.failures.has(&"pump") and app.sortie.events.size()==1,"first saved event")
	var location := app.sortie.f.position
	app.depart(Sortie.CASE,true)
	samples(970)
	check(app.sortie.f.position.is_equal_approx(location),"repeatable flight")
	var wrong := plan.duplicate(true)
	wrong.heading = -30.
	check(not fresh.save(0,wrong),"invalid data refused")
	wrong.heading = 90.
	wrong.events[0][1] = "unknown"
	check(not fresh.save(0,wrong),"unknown event refused")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(library.path_for(0)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(library.directory))


func _start_brazil() -> void:
	_open_library()
	for incident in Cases.REPORTS:
		if incident.get("touch_and_go",false): break
		tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="flight" and app.sortie.mission==Sortie.CASE and app.sortie.cases.touch_and_go,
			"Brazilian case from the library")
	samples(60)
	check(not app.sortie.f.on_ground and app.sortie.f.flaps>0. and app.sortie.events.is_empty(),
			"approach with flaps and no early power restriction")


func _test_reports() -> void:
	_start_brazil()
	# Refaça a interrupção pela cena principal para testar os comandos e o registro do resultado.
	var s := app.sortie
	for i in 500:
		if s.f.agl_m < 4.: break
		samples(12)
	motion(JOY_AXIS_TRIGGER_LEFT, 1.)
	motion(JOY_AXIS_LEFT_Y, 75./127.)
	for i in 60:
		if s.f.touchdowns: break
		samples(12)
	motion(JOY_AXIS_TRIGGER_LEFT, 0.)
	motion(JOY_AXIS_LEFT_Y, 0.)
	check(s.f.touchdowns == 1 and s.events.is_empty(), "touchdown before the event")
	tap(JOY_BUTTON_B)
	samples(60)
	motion(JOY_AXIS_TRIGGER_RIGHT, 1.)
	samples(420)
	motion(JOY_AXIS_TRIGGER_RIGHT, 0.)
	check(s.events.size() == 1 and s.f.flaps == 20. and s.f.throttle > .99
			and s.f.power <= Cases.GO_AROUND_POWER, "go-around with low power")
	motion(JOY_AXIS_TRIGGER_LEFT, 1.)
	_button(JOY_BUTTON_A,true)
	samples(20*120)
	_button(JOY_BUTTON_A,false)
	motion(JOY_AXIS_TRIGGER_LEFT, 0.)
	check(s.final_state == "Missão cumprida" and app.cfg.best.get(s.score_key()) == s.score(), "case score")
	app.sortie.cases.select(0)
	app.depart(Sortie.CASE)
	samples(12*120)
	check(app.sortie.f.power <= .051 and app.sortie.first_event,"5% power")
	check(app.sortie.f.throttle==app.pilot.command.throttle and app.sortie.f.throttle>.051,"lever stays at command")
	app.sortie.cases.select(1)
	app.depart(Sortie.CASE)
	samples(15*120)
	check(not app.sortie.f.engine_running,"first starvation")
	check(app.sortie.f.fuel,"fuel selector stays open")
	samples(23*120)
	check(app.sortie.f.engine_running,"flow recovered")
	samples(21*120)
	check(not app.sortie.f.engine_running and app.sortie.f.fuel_l==0.,"second starvation")
	check(not app.sortie.f.crashed,"scenario remains controllable")
	_test_recording()


func _test_recording() -> void:
	var saved := app.sortie.f.position
	var time := app.sortie.elapsed
	var engine := app.sortie.f.engine_running
	tap(JOY_BUTTON_START)
	for i in 4: tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="review" and app.sortie.elapsed<time,"review opens")
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_LEFT_SHOULDER)
	tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_A)
	var t := app.sortie.elapsed
	for i in 60: app._process(1./60.)
	check(is_equal_approx(app.sortie.elapsed-t,.5),"play at half speed")
	tap(JOY_BUTTON_Y)
	check(app.camera.cockpit,"replay camera")
	tap(JOY_BUTTON_B)
	check(app.menu.screen=="pause" and not app.camera.cockpit,"exit restores view")
	check(saved==app.sortie.f.position and time==app.sortie.elapsed and engine==app.sortie.f.engine_running,"exit preserves full state")
	tap(JOY_BUTTON_A)
	check(app.menu.screen=="review","reopen")
	tap(JOY_BUTTON_LEFT_SHOULDER)
	tap(JOY_BUTTON_X)
	check(app.menu.screen=="flight" and app.recorder.practice and app.sortie.elapsed<time,"take control")
	check(app.sortie.f.engine_running,"back before second failure")
	samples(17*120)
	check(app.sortie.f.fuel_l==0. and not app.sortie.f.engine_running,"event repeats")


func _test_cold_start() -> void:
	app.sortie.origin = 6
	app.sortie.sky = 3
	app.depart(0)
	samples(124)
	check(app.region.daylight==1 and app.region.weather==0,"sunset preset")
	check(app.pilot.system_index==4 and app.sortie.f.rpm<1. and not app.sortie.f.engine_running,"cold engine at the stand")
	_button(JOY_BUTTON_DPAD_UP,true)
	samples(120)
	_button(JOY_BUTTON_DPAD_UP,false)
	samples(120)
	check(app.sortie.f.engine_running and app.sortie.f.rpm>670.,"starter turns over engine")
	app.sortie.sky = 4
	app.depart(0)
	check(app.region.daylight==2 and app.region.weather==0,"mist preset")
	app.sortie.trigger(&"storm")
	check(app.region.weather==2,"weather override")
	app.sortie.sky = 5
	app.depart(0)
	check(app.region.daylight==3 and app.region.weather==0,"moonlit sky")
	app.sortie.trigger(&"storm")
	check(app.region.weather==2 and app.region.daylight==3,"storm preserves time of night")
	app.sortie.sky = 0


func _test_assistance() -> void:
	app.home()
	app.menu.show_page("options")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(not app.pilot.assisted and app.pilot.auto_rudder,"rudder only")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(not app.pilot.assisted and not app.pilot.auto_rudder,"manual")
	tap(JOY_BUTTON_DPAD_RIGHT)
	app.sortie.origin = 2
	app.sortie.custom_failure = Sortie.FAULTS.find(&"pump")
	app.sortie.custom_delay = 1.
	app.sortie.sky = 0
	app.depart(0)
	app.sortie.trigger(&"alternator")
	samples(132)
	check(app.sortie.f.failures.has(&"alternator") and app.sortie.f.failures.has(&"pump"),"manual does not cancel scheduled")
	check(app.pilot.command.auto_rudder and not app.pilot.command.assisted,"command retained")
