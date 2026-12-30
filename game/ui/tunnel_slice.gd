# SPDX-License-Identifier: GPL-3.0-only
extends "res://ui/tunnel_compare.gd"
## Janela do corte. As medições ocorrem com o relógio da bancada parado.


func _toggle_spatial() -> void:
	if not _has_volume() or _pair_task>=0: return
	_held_depth = 0
	_turning = false
	_zoom_axis = 0
	_held_cell = Vector2i.ZERO
	hits.clear()
	if spatial:
		spatial.leave()
		spatial = null
		wide = _wide_before
		if _initial_before: _volume_action()
	else:
		_wide_before = wide
		wide = true
		# As linhas são do volume projetado. O plano usa o mesmo campo
		# até voltar ao mapa, preservando o canal e a camada escolhidos.
		_initial_before = not _projected()
		if _initial_before: _volume_action()
		spatial = SpatialCut.new()
		stage.add_child(spatial)
		spatial.enter(stage,_volume,cut,cut_texture)
	# A troca de tamanho usa o mesmo caminho da vista ampla.
	if has_method("_resize"): call("_resize")
	stage.sync(0.)
	queue_redraw()


func _spatial_move(dt: float) -> void:
	var pilot = app.pilot
	pilot.read_axes()
	var move: Vector2 = pilot.camera_axis*pilot.camera_sensitivity
	move += Vector2(int(pilot.key(KEY_D))-int(pilot.key(KEY_A)),int(pilot.key(KEY_S))-int(pilot.key(KEY_W)))
	if move.length_squared()>.00001: stage.orbit(move*dt*1.9)
	var zoom: int = _zoom_axis+int(pilot.key(KEY_MINUS))-int(pilot.key(KEY_EQUAL))
	if zoom: spatial.zoom(zoom*dt*1.45)
	spatial.update(dt,cut_at)


func _spatial_view() -> void:
	hits.clear()
	var area := camera_rect()
	draw_rect(area,INK)
	draw_texture_rect(_glow,area,false)
	if DisplayServer.get_name()!="headless": draw_texture_rect(vp.get_texture(),area,false)
	var x := area.position.x+32.
	var y := area.position.y+26.
	var pad: bool = app.pilot.prefer_pad
	var value := cut.center.dot(Slice.NORMAL[cut.plane])
	draw_rect(Rect2(x,y,401,109),Color(DEEP,.9))
	var title := "Volume 3D"
	if _delta and spatial.section.visible:
		title = "Δ no volume" if _initial_before else "Δ Atual − base"
	_txt(title,x+21.,y+43.,31,PAPER,TALL)
	_right(Slice.DEPTH[cut.plane]+" = "+_coordinate(value),x+379.,y+41.,22,MINT)
	_button("prev_layer","L2  −" if pad else "Q  −",x+20.,y+57.,78,40)
	_txt("Camada   %02d / %d" % [_depth+1,Volume.DEPTH],x+98.,y+84.,22,PAPER,SEMI,205,HORIZONTAL_ALIGNMENT_CENTER)
	_button("next_layer","R2  +" if pad else "E  +",x+303.,y+57.,78,40)
	var back := "Voltar ao inicial" if _initial_before else "Voltar ao mapa"
	_button("spatial",back+"   ·   "+("Círculo" if pad else "Esc"),area.end.x-306.,y,274,53)
	var text := "Arrastar   Girar     ·     Roda   Zoom     ·     R   Centralizar"
	if pad: text = "Analógico direito   Girar     ·     L1 / R1   Zoom     ·     R3   Centralizar"
	y = area.end.y-92.
	draw_rect(Rect2(area.position.x,y,area.size.x,92.),Color(DEEP,.89))
	_button("plane",("Quadrado" if pad else "F")+"   Plano",x,y+20.,168,52,spatial.section.visible,0,20,MINT)
	_button("streams",("Cruz" if pad else "Espaço")+("   Linhas atuais" if _delta else "   Linhas"),x+179.,y+20.,218,52,spatial.filaments.visible,0,20,MINT)
	_button("channel",("Triângulo" if pad else "V")+"   "+CHANNELS[cut_metric],x+408.,y+20.,220,52,false,0,20)
	if spatial.section.visible:
		var limits := _range()
		_right(_num(limits.x),x+742.,y+54.,21,PAPER,SEMI,105)
		for i in 127: draw_rect(Rect2(x+755.+i*2.,y+38.,2.1,16.),_shade(i/126.))
		_txt(_num(limits.y)+" "+Slice.UNITS[cut_metric],x+1024.,y+54.,21,PAPER,SEMI)
	_right(text,area.end.x-36.,y+54.,20,DIM,SEMI,690.)


func _spatial_mouse(event: InputEventMouse) -> void:
	pointer = event.position-offset()
	if event is InputEventMouseMotion:
		if _turning: stage.orbit(event.relative*.004)
		return
	if not event is InputEventMouseButton: return
	if not event.pressed:
		_turning = false
		return
	if event.button_index==MOUSE_BUTTON_WHEEL_UP: spatial.zoom(-.12)
	elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: spatial.zoom(.12)
	elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		for h in hits:
			if not h.rect.has_point(pointer): continue
			match h.key:
				"spatial": _toggle_spatial()
				"prev_layer": _move_depth(-1)
				"next_layer": _move_depth(1)
				"plane": spatial.hide_plane()
				"streams": spatial.filaments.visible = not spatial.filaments.visible
				"channel":
					cut_metric = (cut_metric+1)%3
					_color_cut()
			return
		_turning = true


func _end_volume(wait := true) -> void:
	_end_pair(wait)
	_held_depth = 0
	_depth = Volume.MIDDLE
	if _volume_task>=0:
		_discard = true
		_volume.stop()
		if not wait: return
		WorkerThreadPool.wait_for_task_completion(_volume_task)
		_volume_task = -1
	_volume = null


func _check_volume() -> void:
	if _volume_task<0 or not WorkerThreadPool.is_task_completed(_volume_task): return
	WorkerThreadPool.wait_for_task_completion(_volume_task)
	_volume_task = -1
	if _discard or _volume.source!=cut:
		_volume = null
		return
	if not _volume.result:
		_resume_pair = false
		notify(_volume.error)
		_volume = null
		return
	cut = _volume.result
	_color_cut()
	if _resume_pair:
		_resume_pair = false
		_pair_action()


func _move_depth(delta: int) -> void:
	if not _has_volume(): return
	var next := clampi(_depth+delta,0,Volume.DEPTH-1)
	if next==_depth: return
	cut = _volume.sections[next] if _projected() else _volume.bases[next]
	_depth = next
	_color_cut()


func _cut_axis(event: InputEventJoypadMotion) -> void:
	if not _has_volume() or event.device!=app.pilot.pad: return
	if event.axis not in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]: return
	var step := -1 if event.axis==JOY_AXIS_TRIGGER_LEFT else 1
	if event.axis_value<.24 and step==_held_depth: _held_depth = 0
	elif event.axis_value>.61 and not _held_depth:
		app.pilot.prefer_pad = true
		_held_depth = step
		_depth_repeat = .32
		_move_depth(step)


func _volume_action() -> void:
	if not cut or not cut_ready: return
	if _volume_task>=0:
		_end_volume(false)
		notify("Cálculo cancelado. O corte inicial foi mantido.")
		return
	message_s = 0.
	if _volume:
		cut = _volume.bases[_depth] if _projected() else _volume.sections[_depth]
		_color_cut()
		return
	_discard = false
	var comparing := _delta!=null
	_end_pair()
	if comparing:
		_color_cut()
		_resume_pair = true
	_volume = Volume.new(cut)
	_volume_task = WorkerThreadPool.add_task(_volume.run,false,"Conservação de massa no túnel")
	if _volume_task<0:
		_resume_pair = false
		notify("Não foi possível iniciar a medição.")
		_volume = null


func _open_cut(orientation := 0) -> void:
	_end_volume(false)
	cut = Slice.new()
	cut.plane = orientation
	cut_at = Slice.MID
	cut_ready = false
	cut_texture = null
	_cut_waiting = true
	_held_cell = Vector2i.ZERO
	stage.trails.active = true
	message_s = 0.
	hits.clear()


func _close_cut(put_probe := false) -> void:
	if spatial: _toggle_spatial()
	_end_volume(false)
	if put_probe and cut_ready:
		var point := cut.position(cut_at.x,cut_at.y)
		var limit := bench.diameter*.93 if bench.generic else 9.
		panel.probe.point = point.clamp(Vector3.ONE*-limit,Vector3.ONE*limit)
		panel.probe.name_ = "Livre"
		panel.probe.axis = 1 if cut.plane!=2 else 2
		panel.rebuild()
		_probe_sample()
	cut = null
	cut_texture = null
	cut_ready = false
	_held_cell = Vector2i.ZERO
	hits.clear()


func _cut_tick(dt: float) -> void:
	if spatial: _spatial_move(dt)
	if _held_depth:
		_depth_repeat -= dt
		if _depth_repeat<=0.:
			_depth_repeat = .09
			_move_depth(_held_depth)
	if _held_cell!=Vector2i.ZERO:
		_next_cell -= dt
		if _next_cell<=0.:
			_move_cell(_held_cell)
			_next_cell = .047
	if cut_ready: return
	if _cut_waiting:
		var guide := stage.trails.current_skin(bench) if not bench.generic else null
		if not guide and not bench.generic: return
		cut.begin(bench,panel.probe.point,panel.probe.width,cut.plane,guide)
		_cut_waiting = false
	# Uma coluna da planta de uma malha importada exige 49 raios
	# independentes. Conferir o relógio também no interior da coluna.
	var detailed := cut.plane==2 and bench.generic!=null
	var rows := 4 if detailed else Slice.H
	var deadline := Time.get_ticks_usec()+(4200 if detailed else 2000)
	while not cut_ready:
		cut_ready = cut.advance(1,rows)
		if Time.get_ticks_usec()>=deadline: break
	if cut_ready: _color_cut()


func _move_cell(delta: Vector2i) -> void:
	cut_at = (cut_at+delta).clamp(Vector2i.ZERO,2*Slice.MID)
	queue_redraw()


## Uma troca de corte invalida os segmentos. Mover a mira só altera a leitura.
func _arrow_points() -> PackedVector2Array:
	if not _cut_segments.is_empty(): return _cut_segments
	var vectors := _delta.flow if _delta else cut.flow
	var mask := _delta.mask if _delta else cut.mask
	var active := Compare.BOTH if _delta else 1
	# A componente fora do plano não deve ocultar um giro fraco.
	# A direção vem das duas componentes tangentes visíveis.
	var normal: Vector3 = Slice.NORMAL[cut.plane]
	var peak_sq := .0001
	for j in range(4,Slice.H-2,5):
		for i in range(3,Slice.W-2,5):
			var k := j*Slice.W+i
			if mask[k]==active:
				peak_sq = maxf(peak_sq,vectors[k].slide(normal).length_squared())
	var peak := sqrt(peak_sq)
	for j in range(4,Slice.H-2,5):
		for i in range(3,Slice.W-2,5):
			var k := j*Slice.W+i
			if mask[k]!=active: continue
			var v := vectors[k]
			var flat := Vector2(v.dot(Slice.AXIS_H[cut.plane]),-v.dot(Slice.AXIS_V[cut.plane]))
			var m := flat.length()
			if m<.025*peak: continue
			var p := MAP.position+(Vector2(i,j)+Vector2.ONE*.5)*MAP_PIXEL
			var unit := flat/m
			var wing := unit.orthogonal()
			var length := clampf(19.*sqrt(m/peak),6.,19.)
			var hop := Vector2i((unit*(length/MAP_PIXEL)).round())
			if mask[cut.index(Vector2i(i,j)+hop)]!=active or mask[cut.index(Vector2i(i,j)-hop)]!=active: continue
			var tip := p+unit*length
			var base := p-unit*length
			var r := minf(10.,length*.88)
			var upper := tip-unit*r+wing*r*.55
			var lower := tip-unit*r-wing*r*.55
			_cut_segments.append(base)
			_cut_segments.append(tip)
			_cut_segments.append(upper)
			_cut_segments.append(tip)
			_cut_segments.append(tip)
			_cut_segments.append(lower)
	return _cut_segments


func _arrows_cut() -> void:
	var points := _arrow_points()
	if points.is_empty(): return
	draw_multiline(points,Color(DEEP,.82),4.,true)
	draw_multiline(points,PAPER,1.7,true)


func _cut_point() -> void:
	var k := cut.index(cut_at)
	var p := cut.position(cut_at.x,cut_at.y)
	if _delta: _delta_point(k,p)
	else: _current_point(k,p)
	var pos := MAP.position+(Vector2(cut_at)+Vector2.ONE*.5)*MAP_PIXEL
	draw_circle(pos,5.,DEEP,true,-1.,true)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(.5*PI*i)
		draw_line(pos+axis*5.,pos+axis*20.,DEEP,5.,true)
		draw_line(pos+axis*5.,pos+axis*20.,PAPER,2.,true)
	draw_circle(pos,3.,GOLD,true,-1.,true)


func _port_info() -> String:
	for port in _volume.ports:
		if port.blocked: return "Boca obstruída. Confira a posição do motor."
		if port.clipped: return "Seção parcial. Centralize ou amplie o corte."
		if not port.resolved: return "Boca sem resolução. Reduza a extensão."
	if _volume.ports.size()==1:
		var port := _volume.ports[0]
		var name_ := "Saída" if port.outlet else "Admissão"
		return name_+"   "+_num(port.measured_kg_s,3)+" kg/s   ·   Sem ondas de choque"
	var inflow := 0.
	var outflow := 0.
	for port in _volume.ports:
		if port.outlet: outflow += port.measured_kg_s
		else: inflow += port.measured_kg_s
	return "Admissão   "+_num(inflow,3)+" kg/s   ·   Saída   "+_num(outflow,3)+" kg/s"


func _map_window() -> void:
	if spatial:
		_spatial_view()
		return
	_txt("Atual − base" if _delta else "Corte do fluxo",124,166,46,PAPER,TALL)
	var anchor := cut.center if cut_ready else panel.probe.point
	var axis: Vector3 = Slice.NORMAL[cut.plane]
	var wind_type := "Cauda " if bench.wind.z<-.001 else "Vento "
	var desc := "%s = %s   ·   %s m/s   ·   %s" % [
		Slice.DEPTH[cut.plane],_coordinate(anchor.dot(axis)),wind_type+_num(bench.wind.length()),
		"Volume 3D" if _projected() else "Campo inicial"]
	_txt(desc,465,163,21,DIM,SEMI,515)
	if _has_volume():
		_button("prev_layer","L2  −" if app.pilot.prefer_pad else "Q  −",988,122,80,52,false,0,20)
		_txt("Camada   %02d / %d" % [_depth+1,Volume.DEPTH],1068,156,22,MINT,SEMI,190,HORIZONTAL_ALIGNMENT_CENTER)
		_button("next_layer","R2  +" if app.pilot.prefer_pad else "E  +",1258,122,80,52,false,0,20)
		if _pair_task<0:
			var view := "Ver em 3D" if _projected() else "Projeção 3D"
			_button("spatial",view+"   ·   "+("Create" if app.pilot.prefer_pad else "Z"),1361,122,249,52,true,0,21,MINT)
	for i in 3:
		_button("section",PLANES[i],124+167*i,207,159,52,cut.plane==i,i,22,MINT)
		_button("layer",CHANNELS[i],698+182*i,207,174,52,cut_metric==i,i,22,GOLD)
	_button("arrows","Mudança do vetor" if _delta else "Setas no plano",1302,207,230,52,cut_arrows,0,21,MINT)
	if not cut_ready:
		_txt("Medindo o corte    %d %%" % roundi(100.*cut.progress/Slice.W),237,523,30,PAPER,SEMI)
		_line(237,564,900,RULE,5.)
		_line(237,564,900.*cut.progress/Slice.W,MINT,5.)
		return
	var key := "L3" if app.pilot.prefer_pad else "B"
	var label := "Ver inicial" if _projected() else "Volume 3D"
	if _volume_task>=0: label = "Cancelar"
	_button("volume",label+"   ·   "+key,1542,207,252,52,false,0,21,MINT)
	draw_rect(MAP,DEEP)
	draw_texture_rect(cut_texture,MAP,false)
	if cut_arrows: _arrows_cut()
	draw_rect(MAP,RULE,false,1.4)
	var digits := 5 if cut.step<.0001 else (4 if cut.step<.001 else 2)
	for i in 5:
		var x := MAP.position.x+MAP_PIXEL*(.5+(Slice.W-1)*i*.25)
		draw_line(Vector2(x,833.),Vector2(x,842.),DIM,2.)
		var value := cut.position(i*24,24).dot(Slice.AXIS_H[cut.plane])
		_txt(_num(value,digits),x-53.,864,18,DIM,SEMI,106.,HORIZONTAL_ALIGNMENT_CENTER)
	for j in 3:
		var y := MAP.position.y+MAP_PIXEL*(.5+(Slice.H-1)*j*.5)
		draw_line(Vector2(158.,y),Vector2(168.,y),DIM,2.)
		var value := cut.position(48,j*24).dot(Slice.AXIS_V[cut.plane])
		_right(_num(value,0 if absf(value)>=1000. else digits),149.,y+6.,17,DIM,SEMI,70.)
	_txt(Slice.LABEL_V[cut.plane]+" (m)",91,284,18,PAPER,SEMI)
	_txt(Slice.LABEL_H[cut.plane]+" (m)",1292,864,18,PAPER,SEMI)
	_cut_point()
	var range_ := _range()
	for i in 145: draw_rect(Rect2(256+i*3.,899,3.1,15.),_shade(i/144.))
	var decimals := 2 if range_.y-range_.x<10. else 1
	_right(_num(range_.x,decimals),241.,914.,20,PAPER)
	_txt(_num(range_.y,decimals)+" "+Slice.UNITS[cut_metric],706,914,20,PAPER,SEMI)
	if _delta:
		_txt("Δ na camada",855,914,18,DIM)
	else:
		draw_rect(Rect2(852,898,18.,18.),DEEP)
		_txt("Sem ar",882,914,19,DIM)
	_pair_button()
	if _pair_task>=0:
		var ratio := _pair.progress()
		_txt("Calculando a base    %d %%" % roundi(100.*ratio),1302,800,20,MINT,SEMI)
		_line(1302,822,492,RULE,5.)
		_line(1302,822,ratio*492,MINT,5.)
	elif _volume_task>=0:
		var ratio := _volume.progress()
		_txt("Equilibrando o fluxo em 3D    %d %%" % roundi(ratio*100.),1302,800,20,MINT,SEMI)
		_line(1302,822,492,RULE,5.)
		_line(1302,822,ratio*492,MINT,5.)
	elif _delta:
		pass
	elif _projected():
		var g := _volume.grid
		_txt("Desequilíbrio máximo por célula",1302,797,20,DIM)
		_right(_num(100.*g.residual/g.reference,4)+" %",1794,797,21,MINT,SEMI)
		var info := "Parede impermeável  ·  ar incompressível"
		if not _volume.ports.is_empty():
			info = _port_info()
		elif not _volume.aperture_faces.is_empty():
			info = "Vazão imposta no furo    "+_num(_volume.bore_measured_m3s,3)+" m³/s"
		elif _volume.source.field._bore_radius>0. and _volume.source.center.distance_to(_volume.source.field.bore_arm)<cut.step*12.:
			info = "Furo sem vazão imposta. Ajuste a extensão."
		elif not cut.density.is_empty():
			info = "Densidade prescrita   ·   Sem ondas de choque"
		elif _volume.max_speed>.3*bench.Air.sound_speed(bench.temperature):
			info = "Alta velocidade. Hipótese incompressível limitada."
		_txt(info,1302,827,20,DIM,SEMI,491)
	else:
		_txt("Setas no plano. Volume 3D ajusta o fluxo entre",1302,800,20,DIM)
		_txt("as células de ar ao redor da sonda.",1302,827,20,DIM)
	_button("transfer","Levar à sonda",1302,879,231,52,false,0,21)
	var label_csv := "Exportar Δ em CSV" if _delta else ("Exportar CSV + VTI" if _projected() else "Exportar CSV")
	_button("slice_csv","Exportando…" if _save_thread>=0 else label_csv,1542,879,252,52,true,0,22,MINT)
	if message_s<=0.:
		draw_rect(Rect2(76,976,1768,55),DEEP)
		var help := "Setas   Mira      ·      C   Plano      ·      V   Leitura      ·      F   Setas      ·      R   Sonda      ·      Enter   Exportar      ·      Esc   Voltar"
		if app.pilot.prefer_pad:
			help = "Direcional   Mira      ·      L1 / R1   Plano      ·      Triângulo   Leitura      ·      Quadrado   Setas      ·      R3   Sonda      ·      Cruz   Exportar      ·      Círculo   Voltar"
		_txt(help,112,1010,20,PAPER,SEMI,1696.,HORIZONTAL_ALIGNMENT_CENTER)


func _cut_mouse(event: InputEventMouse) -> void:
	if spatial:
		_spatial_mouse(event)
		return
	pointer = event.position-offset()
	if MAP.has_point(pointer):
		cut_at = Vector2i((pointer-MAP.position)/MAP_PIXEL)
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_WHEEL_UP: _move_depth(1)
			elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN: _move_depth(-1)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for h in hits:
			if not h.rect.has_point(pointer): continue
			match h.key:
				"dismiss": _close_cut()
				"volume": _volume_action()
				"pair": _pair_action()
				"spatial": _toggle_spatial()
				"prev_layer": _move_depth(-1)
				"next_layer": _move_depth(1)
				"layer":
					cut_metric = h.index
					_color_cut()
				"arrows": cut_arrows = not cut_arrows
				"section": _open_cut(h.index)
				"transfer": _close_cut(true)
				"slice_csv":
					if not app._automated: save_cut()
			return


func _cut_key(event: InputEventKey) -> void:
	if not event.pressed: return
	var dirs := {KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN}
	if dirs.has(event.keycode): _move_cell(dirs[event.keycode]*(5 if event.shift_pressed else 1))
	if event.keycode==KEY_Q: _move_depth(-1)
	if event.keycode==KEY_E: _move_depth(1)
	if event.echo: return
	if event.keycode==KEY_Z:
		_toggle_spatial()
		return
	if spatial and event.keycode!=KEY_V:
		match event.keycode:
			KEY_ESCAPE,KEY_BACKSPACE,KEY_M: _toggle_spatial()
			KEY_F: spatial.hide_plane()
			KEY_SPACE: spatial.filaments.visible = not spatial.filaments.visible
			KEY_R: spatial.reset_camera()
		return
	match event.keycode:
		KEY_ESCAPE,KEY_BACKSPACE,KEY_M: _close_cut()
		KEY_R: _close_cut(true)
		KEY_B: _volume_action()
		KEY_P: _pair_action()
		KEY_ENTER,KEY_KP_ENTER:
			if not app._automated: save_cut()
		KEY_C: _open_cut(wrapi(cut.plane+(2 if event.shift_pressed else 1),0,3))
		KEY_F: cut_arrows = not cut_arrows
		KEY_V:
			cut_metric = (cut_metric+1)%3
			_color_cut()


func _cut_pad(e: InputEventJoypadButton) -> void:
	if e.pressed and e.button_index==JOY_BUTTON_BACK:
		_toggle_spatial()
		return
	if spatial and e.button_index!=JOY_BUTTON_Y:
		if e.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			_zoom_axis = (1 if e.button_index==JOY_BUTTON_LEFT_SHOULDER else -1) if e.pressed else 0
		elif e.pressed:
			match e.button_index:
				JOY_BUTTON_B: _toggle_spatial()
				JOY_BUTTON_X: spatial.hide_plane()
				JOY_BUTTON_A: spatial.filaments.visible = not spatial.filaments.visible
				JOY_BUTTON_RIGHT_STICK: spatial.reset_camera()
		return
	var dirs := {JOY_BUTTON_DPAD_LEFT:Vector2i.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2i.RIGHT,
		JOY_BUTTON_DPAD_UP:Vector2i.UP,JOY_BUTTON_DPAD_DOWN:Vector2i.DOWN}
	if dirs.has(e.button_index):
		_held_cell = dirs[e.button_index] if e.pressed else Vector2i.ZERO
		_move_cell(_held_cell)
		_next_cell = .28
		return
	if not e.pressed: return
	match e.button_index:
		JOY_BUTTON_B: _close_cut()
		JOY_BUTTON_LEFT_STICK: _volume_action()
		JOY_BUTTON_TOUCHPAD: _pair_action()
		JOY_BUTTON_RIGHT_STICK: _close_cut(true)
		JOY_BUTTON_LEFT_SHOULDER: _open_cut((cut.plane+2)%3)
		JOY_BUTTON_RIGHT_SHOULDER: _open_cut((cut.plane+1)%3)
		JOY_BUTTON_A:
			if not app._automated: save_cut()
		JOY_BUTTON_X: cut_arrows = not cut_arrows
		JOY_BUTTON_Y:
			cut_metric = (cut_metric+1)%3
			_color_cut()


## Ao sair do túnel, a raiz mantém apenas os dados privados dos trabalhos.
## Interromper a medição. A escrita já pedida termina em segundo plano.
func release_jobs(pending: Dictionary[int,RefCounted]) -> void:
	_end_pair()
	if _volume_task>=0:
		_volume.stop()
		pending[_volume_task] = _volume
		_volume_task = -1
		_volume = null
	if _save_thread>=0:
		pending[_save_thread] = _save_request
		_save_thread = -1
		_save_request = null


static func export_notice(request: CutExport) -> String:
	if request.error!="": return request.error
	if request.delta: return "Comparação salva em ensaios  ·  "+request.filename
	if request.vtk!="": return "Corte CSV e volume VTI salvos na pasta de ensaios."
	return "Corte salvo em ensaios  ·  "+request.filename


func _finish_cut_file(wait := false) -> void:
	if _save_thread<0 or (not wait and not WorkerThreadPool.is_task_completed(_save_thread)): return
	WorkerThreadPool.wait_for_task_completion(_save_thread)
	_save_thread = -1
	if not _save_request.filename.is_empty():
		export_path = _save_request.folder
		saved_at = _save_request.filename
	notify(export_notice(_save_request))
	_save_request = null


func save_cut(folder := "user://ensaios") -> bool:
	if not cut or not cut_ready or _save_thread>=0: return false
	_save_request = CutExport.new()
	_save_request.folder = ProjectSettings.globalize_path(folder).simplify_path()
	_save_request.cut = cut
	_save_request.delta = _delta
	if _delta: _save_request.base_time = reference.elapsed_s
	_save_request.volume = _volume if _projected() else null
	_save_request.depth = _depth
	_save_request.wind = bench.wind
	_save_request.elapsed = bench.elapsed
	_save_thread = WorkerThreadPool.add_task(_save_request.run,false,"Exportar corte do túnel")
	if _save_thread<0:
		_save_request = null
		notify("Falha ao iniciar a exportação.")
		return false
	notify("Exportando CSV e VTI…" if _projected() and not _delta else "Exportando CSV…")
	return true
