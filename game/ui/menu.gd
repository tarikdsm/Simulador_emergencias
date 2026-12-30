extends Control
## Keyboard, mouse and gamepad share a single focus index.
## Screens only take focus when requested. The HUD never routes input.

const Sortie = preload("res://play/sortie.gd")
const Pilot = preload("res://play/pilot.gd")
const Settings = preload("res://play/settings.gd")
const REG := preload("res://art/fonts/Barlow-Regular.ttf")
const SEMI := preload("res://art/fonts/Barlow-SemiBold.ttf")
const TALL := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const PAPER := Color("f5f3eb")
const DIM := Color("bdd0d3")
const GOLD := Color("ffb656")
const INK := Color("0a1a21")
const MINT := Color("8bd8c4")
const HOME := ["Voo livre","Missões","Cenários","Voos salvos","Teste de vento","Controles","Configurações","Sair"]
const Editor = preload("res://ui/scenario_editor.gd")
var stone := preload("res://ui/meteor_panel.gd").new()
var seat := preload("res://ui/occupant_report.gd").new()
var library := preload("res://ui/library.gd").new()
const PAUSE := ["Continuar","Mapa de voo","Ajuda em voo","Relatório de voo","Rever voo","Salvar voo","Reiniciar","Configurações","Menu inicial"]
const OPTIONS := ["Assistência de voo","Ajustar controle","Câmera inicial","HUD externo","Qualidade gráfica",
		"Tela cheia","Sincronização vertical","Volume","Créditos","Voltar"]
const PROFILE := ["Zona morta","Resposta do manche","Velocidade da câmera","Inverter câmera vertical","Vibração","Voltar"]
const CONFIG := ["Local de saída","Tempo","Vento lateral extra","Combustível","Altura sobre o solo","Velocidade indicada",
		"Pane programada","Início após decolar","Panes aleatórias","Iniciar voo"]
const KEYS := [
	["Acelerar / Reduzir","R2   /   L2","W   /   S"],["Puxar ergue o nariz","Analógico esquerdo","Setas verticais   /   A e D"],
	["Leme","L1   /   R1","Q   /   E"],["Olhar ao redor","Analógico direito","Arrastar com botão direito"],
	["Centralizar câmera","R3","V"],["Trocar câmera","Triângulo","C"],["Mostrar ou ocultar HUD","L3","H"],
	["Frear","Cruz","Espaço"],["Estender / recolher flaps","Quadrado / Círculo","F   /   G"],
	["Selecionar sistema ou pane","Direcional esquerdo / direito","K   /   L"],["Acionar seleção","Direcional para cima","I"],
	["Painel de panes no voo livre","Direcional para baixo","B"],["Mapa / Ajuda","Create / Touchpad","Tab / F1"],
	["Pausa","Options","Esc"]
]

var app
var s: Sortie
var pilot: Pilot
var cfg: Settings
var screen := "home"
var cursor := 0
var history: Array = []
var hits: Array[Rect2] = []
var editor := Editor.new()
var shade := GradientTexture2D.new()
var section_shade := GradientTexture2D.new()
var sky_shade := GradientTexture2D.new()
var _stick_state := Vector2i.ZERO
var _last_mouse := Vector2.INF
var _repeat := 0.
var _intro := 0.
var left := 95.
var top := 0.
var right := 1825.


func bind(host) -> void:
	app = host
	s = host.sortie
	pilot = host.pilot
	cfg = host.cfg
	shade = _backdrop([.94,.84,.55,.12,.01],[0.,.16,.32,.55,.85])
	section_shade = _backdrop([.98,.91,.72,.28,.2],[0.,.31,.58,.83,1.])
	sky_shade = _backdrop([.61,.0],[0.,1.])
	sky_shade.width = 8
	sky_shade.height = 256
	sky_shade.fill_to = Vector2.DOWN
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _backdrop(alphas: Array, stops: Array) -> GradientTexture2D:
	var gradient := Gradient.new()
	var colors := PackedColorArray()
	for a in alphas: colors.append(Color(INK, a))
	gradient.offsets = PackedFloat32Array(stops)
	gradient.colors = colors
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = 1024
	tex.height = 8
	return tex


func show_page(page: String, index := 0, remember := true) -> void:
	if remember and screen != "flight": history.append([screen,cursor])
	if page in ["home","flight","pause"]: history.clear()
	screen = page
	cursor = index
	hits.clear()
	_stick_state = Vector2i.ZERO
	_repeat = .3
	_intro = 0.
	visible = page != "flight"
	if page != "flight": queue_redraw()


func back() -> void:
	if screen in ["archive","store"] and library.busy():
		library.cancel()
		return
	if screen == "home": return
	if screen == "stone": stone.close()
	if screen == "occupant": seat.close(self)
	if screen == "pause": app.resume()
	elif not history.is_empty():
		var last: Array = history.pop_back()
		show_page(last[0],last[1],false)
	else: show_page("home",0,false)


func _count() -> int:
	match screen:
		"home": return HOME.size()
		"pause": return PAUSE.size()
		"archive", "store": return library.entries.size()
		"replace": return 2
		"options": return OPTIONS.size()
		"calibrate": return PROFILE.size()
		"missions": return Sortie.MISSION.size()-1
		"cases": return Sortie.Cases.SLOT_COUNT+Sortie.Cases.REPORTS.size()
		"editor": return Editor.ROWS.size()
		"stone": return stone.NAMES.size()
		"free": return CONFIG.size()
	return 1


func _enabled(i: int) -> bool:
	if screen=="pause" and i in [4,5]: return app.recorder.end>app.recorder.start
	if screen == "editor": return editor.enabled(i)
	if screen == "free":
		if i in [4,5]: return s.origin in [1,2,3]
		if i == 7: return s.custom_failure >= 0
	return true


func _nav(x: int,y: int) -> void:
	if screen=="occupant":
		seat.nav(self,x,y)
		return
	if y:
		cursor = wrapi(cursor+y,0,_count())
		while not _enabled(cursor): cursor = wrapi(cursor+y,0,_count())
	if x:
		_change(x)
	queue_redraw()


func _change(d: int) -> void:
	if screen=="archive" and cursor==0: library.select_demo(self,d)
	if screen == "stone": stone.change(cursor,d)
	if screen == "editor": editor.change(self,d)
	if screen == "free":
		match cursor:
			0: s.origin = wrapi(s.origin+d,0,Sortie.LOCATIONS.size())
			1: s.sky = wrapi(s.sky+d,0,Sortie.WEATHER.size())
			2: s.wind_offset = clampf(s.wind_offset+d,-12.,12.)
			3: s.remaining_l = clampf(roundf(s.remaining_l/10.)*10.+d*10.,10.,200.)
			4: s.custom_height = clampf(s.custom_height + d*50.,100.,2500.)
			5: s.custom_speed = clampf(s.custom_speed+d*2,56.,130.)
			6: s.custom_failure = wrapi(s.custom_failure+d,-1,Sortie.FAULTS.size())
			7: s.custom_delay = clampf(s.custom_delay+d*5.,0.,300.)
			8: s.random_failures = not s.random_failures
	elif screen == "options":
		match cursor:
			0: pilot.set_assistance(wrapi(pilot.assistance()+d,0,3))
			1: show_page("calibrate")
			2: cfg.start_cockpit = not cfg.start_cockpit
			3: cfg.set_hud_mode(wrapi(cfg.hud_mode()+d,0,3))
			4: cfg.quality = wrapi(cfg.quality+d,0,3)
			5: cfg.fullscreen = not cfg.fullscreen
			6: cfg.vsync = not cfg.vsync
			7: cfg.audio = clampi(cfg.audio + d*4, 0,100)
			8: show_page("credits")
			9: back()
		app.apply_settings()
	elif screen == "calibrate":
		match cursor:
			0: pilot.deadzone = clampf(pilot.deadzone+.01*d,.02,.35)
			1: pilot.sensitivity = clampf(pilot.sensitivity+.05*d,.5,1.3)
			2: pilot.camera_sensitivity = clampf(pilot.camera_sensitivity+.1*d,.4,2.)
			3: pilot.invert_camera = not pilot.invert_camera
			4: pilot.vibration = not pilot.vibration
			5: back()
		cfg.save(pilot)


func accept() -> void:
	if not _enabled(cursor): return
	match screen:
		"home":
			match cursor:
				0: show_page("free",9)
				1: show_page("missions")
				2: show_page("cases")
				3: library.open(self,false)
				4: app.open_tunnel()
				5: show_page("controls")
				6: show_page("options")
				7: app.quit_game()
		"archive", "store", "replace": library.accept(self)
		"free":
			if cursor == 9: app.depart(0)
			else: _change(1)
		"missions": app.depart(cursor+1)
		"cases": editor.open(self)
		"stone": stone.confirm(self)
		"editor":
			if cursor == Editor.ROWS.size()-1: editor.launch(self)
			else: _change(1)
		"options", "calibrate": _change(1)
		"report": seat.open(self)
		"occupant": seat.inspect(self)
		"pause":
			match cursor:
				0: app.resume()
				1: app.resume(&"map")
				2: app.resume(&"help")
				3: show_page("report")
				4: app.review.open(app)
				5: library.open(self,true)
				6: app.depart(s.mission, true)
				7: show_page("options")
				8: app.home()
		_: back()
	queue_redraw()


func handle(event: InputEvent) -> void:
	if screen in ["archive","store"] and library.busy():
		library.handle_busy(self,event)
		return
	if screen=="occupant" and seat.handle(self,event): return
	if screen in ["pause","report"]:
		if (event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_P) or (
				event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_TOUCHPAD):
			seat.open(self)
			return
		if screen=="report" and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and seat.button.has_point(event.position):
			seat.open(self)
			return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_DOWN: _nav(0,1)
			JOY_BUTTON_DPAD_UP: _nav(0,-1)
			JOY_BUTTON_DPAD_LEFT: _nav(-1,0)
			JOY_BUTTON_DPAD_RIGHT: _nav(1,0)
			JOY_BUTTON_A: accept()
			JOY_BUTTON_B: back()
			JOY_BUTTON_X: stone.open(self)
			JOY_BUTTON_START:
				if screen == "pause": app.resume()
				elif screen == "free": app.depart(0)
				elif screen in ["missions","cases"]: accept()
				elif screen == "editor": editor.launch(self)
			JOY_BUTTON_Y:
				if screen == "free": app.depart(0)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_UP, KEY_W: _nav(0,-1)
			KEY_DOWN, KEY_S: _nav(0,1)
			KEY_LEFT, KEY_A: _nav(-1,0)
			KEY_RIGHT, KEY_D: _nav(1,0)
			KEY_ESCAPE, KEY_BACKSPACE:
				if not event.echo: back()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not event.echo: accept()
			KEY_F1:
				if screen == "home": show_page("controls")
			KEY_M:
				if not event.echo: stone.open(self)
			KEY_F5:
				if screen == "free": app.depart(0)
				elif screen == "editor": editor.launch(self)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			back()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_nav(0,-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if absf(event.position.y - top - 1012.)<35.:
				var dx: float = event.position.x-left
				if dx >= -18 and dx < 178:
					if screen == "home": accept()
					else: back()
				elif dx >= 181 and dx < 440 and screen not in ["home","report","credits","controls"]:
					accept()
				elif screen in ["pause","report"] and dx>=486. and dx<702.:
					seat.open(self)
				elif screen == "free" and dx>651 and dx<882: app.depart(0)
				elif dx>898. and dx<1250.: stone.open(self)
			else:
				for i in hits.size():
					if _enabled(i) and hits[i].has_point(event.position):
						cursor = i
						if screen=="archive" and i==0 and library.navigate_demo(self,event.position.x-left): break
						var fixed := (screen=="free" and i==9) or (screen=="editor" and i==13) or (screen=="stone" and i>=3)
						if screen in ["free","options","calibrate","editor","stone"] and not fixed and event.position.x < hits[i].get_center().x:
							_change(-1)
						else:
							accept()
						break
	elif event is InputEventMouseMotion and event.position != _last_mouse:
		_last_mouse = event.position
		for i in hits.size():
			if _enabled(i) and hits[i].has_point(event.position): cursor = i


func tick(dt: float) -> void:
	if screen in ["archive","store"] and library.busy():
		queue_redraw()
		return
	if screen == "flight": return
	pilot.read_axes()
	_intro += dt
	_repeat -= dt
	var input := pilot.stick
	var v := Vector2i.ZERO
	if screen != "calibrate" and input.length()>.58:
		if absf(input.x)>absf(input.y): v.x = int(signf(input.x))
		else: v.y = int(signf(input.y))
	if v != Vector2i.ZERO and (v != _stick_state or _repeat<=0.):
		_nav(v.x,v.y)
		_repeat = .18 if v == _stick_state else .38
		pilot.prefer_pad = true
	_stick_state = v
	if screen == "calibrate" or _intro < .5 or Engine.get_process_frames()%5 == 0:
		queue_redraw()


func _txt(text: String,x: float,y: float,px: int,color := PAPER,font: Font = REG, width := -1.,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,Vector2(left+x,top+y),text,align,width,px,color)


func _rule(x: float,y: float,w: float,c: Color,stroke := 1.) -> void:
	draw_line(Vector2(left+x,top+y),Vector2(left+x+w,top+y),c,stroke,true)


func _arrow(x: float,y: float,side: float,color: Color,dim := 7.) -> void:
	var p := Vector2(left+x,top+y)
	draw_polyline(PackedVector2Array([p+Vector2(-dim*side,-dim),p,p+Vector2(-dim*side,dim)]),color,2.5,true)


func _badge(x: float,y: float,label: String) -> void:
	var p := Vector2(left+x,top+y)
	if label == "cross" or label=="back":
		draw_arc(p,14.,0,TAU,32,PAPER,1.7,true)
		if label == "cross":
			draw_line(p-Vector2(6.,6.),p+Vector2(6.,6.),PAPER,1.8,true)
			draw_line(p-Vector2(6.,-6.),p+Vector2(6.,-6.),PAPER,1.8,true)
		else: draw_arc(p,7.7,0.,TAU,24,PAPER,1.55,true)
	else:
		var w := SEMI.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x + 22.
		draw_rect(Rect2(p-Vector2(0,15),Vector2(w,30)),Color(PAPER,.83),false,1.3,true)
		_txt(label,x,y+6.,17,PAPER,SEMI,w,HORIZONTAL_ALIGNMENT_CENTER)


func _header() -> void:
	# A heading indicator and a descending ridge line form the venue's mark.
	var origin := Vector2(left+26.,top+73.)
	draw_arc(origin,22.,.65,TAU-.65,42,Color(PAPER,.92),2.1,true)
	draw_colored_polygon(PackedVector2Array([origin+Vector2(-11,12),origin+Vector2(0,-15),origin+Vector2(11,12),origin+Vector2(0,6)]),GOLD)
	_rule(26.,73.,27.,GOLD,2.)
	_txt("SERRA DO VENTO",69,81,25,PAPER,SEMI)
	var x := right-left
	_txt("PT-SDV",x-410,77,21,PAPER,SEMI,410,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt("MONOMOTOR DE ASA ALTA",x-410,104,17,Color(PAPER,.9),REG,410,HORIZONTAL_ALIGNMENT_RIGHT)


func _footer() -> void:
	var pad := pilot.prefer_pad
	var y := 1012.
	if screen in ["archive","store"] and library.busy():
		_badge(15,y,"back" if pad else "Esc")
		_txt("Cancelar",48 if pad else 82,y+8,22,PAPER,SEMI)
		return
	if screen != "home":
		_badge(15,y,"back" if pad else "Esc")
		_txt("Voltar",48 if pad else 82,y+8,22,PAPER,SEMI)
		if screen not in ["report","controls","credits"]:
			_badge(208.,y,"cross" if pad else "Enter")
			_txt("Confirmar",241 if pad else 296,y+8,22,PAPER,SEMI)
	else:
		_badge(15,y,"cross" if pad else "Enter")
		_txt("Selecionar",51 if pad else 108,y+8,22,PAPER,SEMI)
	if screen in ["free","options","calibrate","editor","stone"]:
		_arrow(468,y,-1.,PAPER)
		_arrow(509,y,1.,PAPER)
		_txt("Ajustar",530,y+8,22,PAPER,SEMI)
		if screen == "free":
			_badge(689.,y,"Options" if pad else "F5")
			_txt("Voar",790 if pad else 755,y+8,22,PAPER,SEMI)
		if stone.available(self):
			_badge(917.,y,"Quadrado" if pad else "M")
			_txt("Ajustar meteorito",1035. if pad else 972.,y+8.,22,GOLD,SEMI)
	elif screen=="archive" and cursor==0:
		_arrow(468,y,-1.,PAPER)
		_arrow(509,y,1.,PAPER)
		_txt("Trocar exemplo",530,y+8,22,PAPER,SEMI)
	elif screen in ["report","pause"]:
		_badge(504.,y,"Touchpad" if pad else "P")
		_txt("Piloto",615. if pad else 548.,y+8.,22,MINT,SEMI)
	var info := Input.get_joy_name(pilot.pad) if pilot.pad >=0 else "Teclado e mouse"
	_txt(info,right-left-450.,y+8,20,PAPER,REG,450,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_circle(Vector2(right+19.,top+y+1.),5.,MINT)


func _button(i: int,title: String,y: float,w: float,spacing: float,value := "", size_px := 30, force := false) -> void:
	var active := i == cursor or force
	var rect := Rect2(left,top+y, w,spacing-3)
	hits.append(rect)
	if active:
		var hover := Color(GOLD,.99)
		draw_rect(rect,hover)
	else:
		_rule(0,y+spacing-2,w,Color(PAPER,.18))
	var shade_color := INK if active else PAPER
	if not _enabled(i): shade_color = Color(DIM,.57)
	_txt(title,23,y+spacing*.5+size_px*.31,size_px,shade_color,SEMI)
	if value != "":
		_txt(value,w*.41,y+spacing*.5+size_px*.28,size_px-2,shade_color,REG,w*.59-46,HORIZONTAL_ALIGNMENT_RIGHT)
		if active:
			_arrow(w-21,y+spacing*.5,1.,INK,5.)
			_arrow(w*.46,y+spacing*.5,-1.,INK,5.)
	elif active:
		_arrow(w-30,y+spacing*.5,1.,INK,8.)


func _heading(name: String,tag: String) -> void:
	_rule(0,172,40,GOLD,3.)
	_txt(tag,55,179,20,GOLD,SEMI)
	_txt(name,0,260,74,PAPER,TALL)


func _draw() -> void:
	if app == null or screen == "flight": return
	left = (size.x - 1920.)*.5 + 96.
	top = (size.y - 1080.)*.5
	right = size.x-left
	hits.clear()
	if screen=="review":
		app.review.draw(self)
		return
	draw_texture_rect(shade if screen == "home" else section_shade, Rect2(Vector2.ZERO,size),false)
	draw_texture_rect(sky_shade,Rect2(0.,0.,size.x,top+214.),false)
	if screen in ["controls","credits","report","occupant","missions","calibrate","cases","editor","stone","archive","store","replace"]:
		draw_rect(Rect2(Vector2.ZERO,size), Color(INK,.59))
	var lower := Rect2(0,top+937.,size.x,size.y-top-937.)
	draw_rect(lower,Color(INK,.72))
	_rule(0,937,right-left,Color(PAPER,.15))
	_header()
	match screen:
		"home": _home()
		"missions": _missions()
		"archive", "store", "replace": library.draw(self)
		"cases": editor.library(self)
		"editor": editor.editor(self)
		"stone": stone.draw(self)
		"free": _free_flight()
		"options": _options()
		"calibrate": _calibrate()
		"controls": _reference()
		"credits": _credits()
		"report": _report()
		"occupant":
			seat.draw(self)
			return
		"pause":
			_heading("Voo pausado","PT-SDV    /    " + s.title().to_upper())
			for i in PAUSE.size(): _button(i,PAUSE[i],301+i*66,560,66)
			if not s.final_state.is_empty(): _txt(s.final_state,670,396,54,GOLD,TALL)
			if cursor==3 or (not s.final_state.is_empty() and cursor not in [4,5]):
				_txt("Piloto   ·   "+seat.O.STATUS[s.f.occupant.state],670,494,32,seat.color(s.f.occupant),SEMI)
				if cursor==3: _txt("Abra o relatório para conferir danos, sensores e ocorrências.",670,555,25,PAPER,SEMI)
			elif cursor==4:
				_txt("Veja os últimos dois minutos ou retome de um ponto anterior.",670,643,26,PAPER,SEMI)
				_txt("Uma retomada vale como treino e não muda seu recorde.",670,682,23,DIM)
			elif cursor==5:
				_txt("Guarde até dois minutos deste voo no computador.",670,670,26,PAPER,SEMI)
				_txt("Para rever e treinar depois, escolha Voos salvos no início.",670,709,23,DIM)
	_footer()


func _home() -> void:
	_rule(0,223,45,GOLD,3.)
	_txt("SIMULADOR DE EMERGÊNCIAS AÉREAS",64,230,20,GOLD,SEMI)
	_txt("SERRA", -4,357,145,PAPER,TALL)
	_txt("DO VENTO", -4,470,145,PAPER,TALL)
	for i in HOME.size():
		_button(i,HOME[i],506+52*i,465,52,"",29)


func _missions() -> void:
	_heading("Missões","ESCOLHA UM CENÁRIO")
	var id := cursor+1
	var total := Sortie.MISSION.size()-1
	var first := clampi(cursor-8,0,maxi(total-11,0))
	for i in first: hits.append(Rect2())
	_txt("%02d   /   %02d" % [id,total],533,253,24,DIM,SEMI)
	for i in range(first,mini(first+11,total)):
		var done := cfg.best.has(str(i+1))
		var y := 298.+(i-first)*54.
		_button(i,"%02d     %s" % [i+1,Sortie.MISSION[i+1][0]],y,646,54,"",26)
		if done: _txt("OK",535,y+34.,20,INK if cursor==i else MINT,SEMI)
	if total>11:
		draw_rect(Rect2(left+664.,top+298.,3.,594.),Color(PAPER,.17))
		draw_rect(Rect2(left+664.,top+298.+594.*first/total,3.,594.*11./total),GOLD)
	var info: Array = Sortie.MISSION[cursor+1]
	_txt(info[2],748,362,22,GOLD,SEMI)
	_txt(info[0],748,436,58,PAPER,TALL)
	draw_multiline_string(REG,Vector2(left+748,top+501),info[1],HORIZONTAL_ALIGNMENT_LEFT,715,32,5,PAPER)
	_rule(748,639,706,Color(PAPER,.4))
	_txt("CONDIÇÕES",748,686,20,DIM,SEMI)
	var weather := {5:"Chuva e rajadas",Sortie.DIRT:"Neblina matinal",Sortie.ABORT:"Fim de tarde",
			Sortie.HAIL:"Granizo localizado",Sortie.MICROBURST:"Vento variável"}
	_txt(weather.get(id,"Boa visibilidade"),748,731,29,PAPER,SEMI)
	_txt("INÍCIO",1140,686,20,DIM,SEMI)
	var start := {1:"Pista 36",Sortie.LAKE:"Sobre o lago",Sortie.DIRT:"Sobre a serra",Sortie.ABORT:"Pista de grama"}
	_txt(start.get(id,"Em voo"),1140,731,29,PAPER,SEMI)
	if cfg.best.has(str(id)):
		var metric := "Menor corrida  %d m" if id==Sortie.ABORT else "Melhor toque  %d pés/min"
		_txt("Concluída    •    "+metric % roundi(cfg.best[str(id)]),748,829,23,MINT,SEMI)


func _free_flight() -> void:
	_heading("Voo livre","PLANO DE VOO")
	var start_air := s.origin in [1,2,3]
	var id := s.custom_failure
	var things := [s.LOCATIONS[s.origin],s.WEATHER[s.sky],"%+d m/s" % int(s.wind_offset),"%d litros" % roundi(s.remaining_l),
			"%d m" % int(s.custom_height) if start_air else "No solo",
			"%d nós" % int(s.custom_speed) if start_air else "Parado",
			"Nenhuma" if id<0 else s.NAMES[s.FAULTS[id]],
			"%d segundos" % int(s.custom_delay) if id>=0 else "Sem pane",
			_on(s.random_failures),""]
	for i in CONFIG.size():
		_button(i,CONFIG[i],294+i*59+(13 if i==9 else 0),775,59,things[i],26)
	if not s.free_air.is_empty():
		var air := s.free_air
		var start := s.free_preview()
		var box := Rect2(left+829,top+314,687,370 if start_air else 330)
		draw_rect(box,Color(INK,.89))
		draw_rect(Rect2(box.position,Vector2(4.,box.size.y)),GOLD)
		_txt("ATMOSFERA DO TESTE DE VENTO",860,356,22,GOLD,SEMI)
		_txt(("%.1f hPa    ·    %.1f °C    ·    %.2f m/s²" % [air.p * .01,air.t - 273.15,air.g]).replace(".",","),860,401,29,PAPER,SEMI)
		_txt("Referência a %d m de altitude" % roundi(air.h),860,434,22,DIM)
		_txt("NA PARTIDA    /    %d m" % roundi(start.h),860,487,22,MINT,SEMI)
		_txt(("%.1f hPa    ·    %.1f °C    ·    %.3f kg/m³" % [start.p * .01,start.t - 273.15,start.rho]).replace(".",","),860,528,27,PAPER,SEMI)
		if start_air:
			_txt(("Velocidade real no ar    %.1f m/s    ·    Mach %.3f" % [start.tas,start.mach]).replace(".",","),860,568,24,PAPER,SEMI)
		if start.outside:
			_txt("Condições fora da faixa do modelo de baixa velocidade.",860,box.end.y-top-59,22,GOLD,SEMI)
		_txt("Para restaurar o padrão, abra Atmosfera no teste de vento.",860,box.end.y-top-25,22,DIM)


func _on(value: bool) -> String:
	return "Sim" if value else "Não"


func _options() -> void:
	_heading("Configurações","PREFERÊNCIAS")
	var values := [["Desligada","Só leme","Manche e leme"][pilot.assistance()],"","Cabine" if cfg.start_cockpit else "Externa",
			["Oculto","Essencial","Trajetória"][cfg.hud_mode()],["Desempenho","Equilibrada","Alta"][cfg.quality],_on(cfg.fullscreen),_on(cfg.vsync),str(cfg.audio)+"%","",""]
	for i in OPTIONS.size():
		_button(i,OPTIONS[i],300+i*59,745,59,values[i],27)
	if cursor==0:
		_txt("ASSISTÊNCIA DE VOO",860,357,21,GOLD,SEMI)
		var choice: String = [
			"Controle diretamente o profundor, os ailerons e o leme. O compensador continua disponível.",
			"Você controla o manche. O leme ajuda a coordenar as curvas e a manter a direção no solo.",
			"O manche ajuda a estabilizar a atitude e o leme coordena as curvas. Você decide a trajetória, a potência e o pouso."
		][pilot.assistance()]
		draw_multiline_string(REG,Vector2(left+860.,top+414.),choice,HORIZONTAL_ALIGNMENT_LEFT,652.,28,5,PAPER)
	elif cursor==3:
		_txt("TRAJETÓRIA",860,357,21,GOLD,SEMI)
		const Hud = preload("res://ui/hud.gd")
		Hud.draw_marker(self,Vector2(left+884.,top+409.),true)
		Hud.draw_marker(self,Vector2(left+884.,top+461.),false)
		_txt("Direção do movimento em relação ao solo",932,417,27,PAPER,SEMI)
		_txt("Direção do nariz do avião",932,469,27,PAPER,SEMI)
		_txt("H ou L3 oculta e recupera o último modo.",860,535,23,DIM)


func _calibrate() -> void:
	_heading("Controle","AJUSTE E DIAGNÓSTICO")
	var values := ["%d%%" % roundi(pilot.deadzone*100),"%d%%" % roundi(pilot.sensitivity*100),"%d%%" % roundi(pilot.camera_sensitivity*100),
			_on(pilot.invert_camera),_on(pilot.vibration),""]
	for i in PROFILE.size(): _button(i,PROFILE[i],343+i*77,677,77,values[i],26)
	_txt("Use o direcional neste menu para testar os analógicos livremente.",0,871,22,DIM)
	_txt(Input.get_joy_name(pilot.pad) if pilot.pad >= 0 else "Conecte um controle para testar",805,352,33,GOLD,SEMI)
	for j in 2:
		var c := Vector2(left+955.+370.*j,top+564.)
		var stick := pilot.stick if j==0 else pilot.camera_axis
		draw_circle(c,119.,Color(INK,.6))
		draw_arc(c,119.,0.,TAU,64,DIM,2.,true)
		draw_circle(c,119.*pilot.deadzone,Color(GOLD,.26))
		var raw := Vector2(pilot.axis(JOY_AXIS_LEFT_X),pilot.axis(JOY_AXIS_LEFT_Y)) if j == 0 else Vector2(pilot.axis(JOY_AXIS_RIGHT_X),pilot.axis(JOY_AXIS_RIGHT_Y))
		draw_arc(c+raw.limit_length()*108.,15.,0.,TAU,42,PAPER,1.65,true)
		draw_circle(c+stick*108.,11.,GOLD)
		_txt("Manche" if not j else "Câmera",805+370*j,730,26,PAPER,SEMI,300,HORIZONTAL_ALIGNMENT_CENTER)
		var value := pilot.trigger_l if not j else pilot.trigger_r
		_txt(("L2" if not j else "R2")+"    %d%%" % roundi(value*100),837+370*j,807,22,PAPER,SEMI)
		_rule(837+370*j,832,240.,Color(PAPER,.21),9.)
		_rule(837+370*j,832,240.*value,GOLD,9.)


func _reference() -> void:
	_heading("Controles","TREINADOR    /    PT-SDV")
	for j in 3: _txt(["AÇÃO","DUALSENSE","TECLADO E MOUSE"][j],j*515,322,19,GOLD,SEMI)
	for i in KEYS.size():
		_rule(0,340+i*40.5,1570,Color(PAPER,.12))
		for j in 3: _txt(KEYS[i][j],j*515,369+i*40.5,24,PAPER if j < 2 else DIM,SEMI if j==0 else REG)


func _credits() -> void:
	_heading("Créditos","SERRA DO VENTO    /    "+str(ProjectSettings.get_setting("application/config/version")))
	var lines := ["Simulador aberto de emergências aéreas. Código original sob GPLv3.",
			"Motor Godot 4.8, sob licença MIT. Modelo e relevo gerados para este jogo.",
			"Panoramas e materiais de terreno de Poly Haven, sob CC0.",
			"Barlow e Barlow Condensed, de Jeremy Tribby e colaboradores, sob OFL 1.1.",
			"Efeitos sonoros criados com Sound da OpenAI.",
			"Repositório, fontes e licenças em github.com/tarikdsm/Simulador_emergencias",
			"Uso recreativo. Não serve para treinamento ou orientação de voo real."]
	for i in lines.size(): _txt(lines[i],0,369+i*65,29,PAPER if i<6 else GOLD)


func _report() -> void:
	var f := s.f
	_heading(s.final_state if not s.final_state.is_empty() else "Voo em andamento","RELATÓRIO    /    " + s.title().to_upper())
	seat.summary(self)
	_txt(s.detail,0,311,26,DIM)
	var labels := ["Tempo","Distância","Altura máxima","Combustível","Maior razão no toque","Velocidade no toque"]
	var seconds := floori(s.elapsed+.00001)
	var values := ["%02d:%02d" % [floori(seconds/60.),seconds%60],"%.1f km" % (s.distance_m*.001),"%d m" % int(s.maximum_agl),
			"%.1f litros" % f.fuel_l,"%d pés/min" % int(f.worst_fpm) if f.touchdowns else "—","%d nós" % int(f.touchdown_kt) if f.touchdowns else "—"]
	for i in labels.size():
		_txt(labels[i],0,396+i*63,25,DIM)
		_txt(str(values[i]).replace(".",","),385,396+i*63,29,PAPER,SEMI)
		_rule(0,415+i*63,640,Color(PAPER,.2))
	_txt("DANOS À ESTRUTURA",794,385,21,GOLD,SEMI)
	_txt(("Escape  %d °C     ·     Perda na linha  %.1f L/h" % [roundi(f.exhaust_k-273.15),3600.*f.line_flow_lps]).replace(".",","),794,902,24,GOLD if f.line_source!=&"" else DIM)
	var parts := ["Asa esquerda","Asa direita","Cauda","Motor","Hélice","Fuselagem","Trem esquerdo","Trem direito","Trem dianteiro"]
	for i in f.PARTS.size():
		var id: StringName = f.PARTS[i]
		var damage: float = f.damage[id]
		_txt(parts[i],794,445+i*49.,26,PAPER)
		_rule(1060,436+i*49.,250.,Color(PAPER,.14),7.)
		if damage>0: _rule(1060,436+i*49.,250.*damage,GOLD,7.)
		_txt("Separado" if f.detached[id] else "%d%%" % roundi(damage*100),1350,445+i*49.,23,DIM if damage<.01 else GOLD,SEMI)
	var line := 0
	for i in range(maxi(0,s.events.size()-3),s.events.size()):
		var ev: Dictionary = s.events[i]
		var label: String = ev.what
		if s.meteor.collision_s>=0. and is_equal_approx(ev.t,s.meteor.collision_s):
			label += ("    %.1f kJ    %.1f N·s" % [s.meteor.energy_j*.001,s.meteor.impulse_ns]).replace(".",",")
		var stamp := roundi(ev.t*100.)
		_txt("%02d:%02d,%02d    %s" % [floori(stamp/6000.),floori(stamp/100.)%60,stamp%100,label],0,798+line*36,23,GOLD)
		line += 1
