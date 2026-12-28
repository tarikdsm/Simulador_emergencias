extends RefCounted
## UI for the incident library and the three-event editor. The simulation owns the data.

const Cases = preload("res://play/cases.gd")
const Sortie = preload("res://play/sortie.gd")
const ROWS := ["Posição","Altura sobre o solo","Velocidade","Proa","Combustível","Tempo","Vento lateral",
	"Evento 1","Momento","Evento 2","Momento","Evento 3","Momento","Salvar e voar"]
var slot := 0
var draft := {}
var error := ""


func open(menu) -> void:
	var library: Cases = menu.s.cases
	if menu.cursor < Cases.REPORTS.size():
		library.select(menu.cursor)
		menu.app.depart(Sortie.CASE)
		return
	slot = menu.cursor-Cases.REPORTS.size()
	draft = library.edit(slot)
	error = ""
	menu.show_page("editor")


func launch(menu) -> void:
	if not menu.s.cases.save(slot,draft):
		error = "Não foi possível salvar o cenário."
		return
	menu.s.cases.select(slot+Cases.REPORTS.size())
	menu.app.depart(Sortie.CASE)


func enabled(i: int) -> bool:
	if i in [8,10,12]: return not str(draft.events[(i-8)>>1][1]).is_empty()
	return true


func change(menu,d: int) -> void:
	var i: int = menu.cursor
	var ids: Array = menu.s.cases.choices
	match i:
		0: draft.origin = wrapi(draft.origin+d,0,Cases.PLACES.size())
		1: draft.height = clampf(draft.height+d*25.,75.,2500.)
		2: draft.speed = clampf(draft.speed+d*2,54.,130.)
		3: draft.heading = fposmod(draft.heading+5.*d,360.)
		4: draft.fuel = clampf(draft.fuel+d*5.,0.,200.)
		5: draft.weather = wrapi(draft.weather+d,0,Sortie.WEATHER.size())
		6: draft.wind = clampf(draft.wind+d,-12.,12.)
		7,9,11:
			var e: Array = draft.events[(i-7)>>1]
			var j := wrapi(ids.find(StringName(e[1]))+d,-1,ids.size())
			e[1] = "" if j<0 else String(ids[j])
		8,10,12:
			var e: Array = draft.events[(i-8)>>1]
			e[0] = clampf(e[0]+d*2.,0.,600.)


func library(menu) -> void:
	var reports := Cases.REPORTS.size()
	var step := minf(69.,floorf(462. / (reports + Cases.SLOT_COUNT)))
	var first_slot := 361. + reports * step + 65.
	menu._heading("Cenários","ESTUDOS DE CASO E CRIAÇÃO")
	menu._txt("BASEADOS EM RELATÓRIOS",0.,338.,20,menu.GOLD,menu.SEMI)
	for i in reports:
		menu._button(i,Cases.REPORTS[i].title,361.+i*step,645.,step,"",29)
	menu._txt("MEUS CENÁRIOS",0.,first_slot-23.,20,menu.GOLD,menu.SEMI)
	for i in Cases.SLOT_COUNT:
		var slot_name := "Criar cenário" if menu.s.cases.slots[i].is_empty() else "Editar e voar"
		menu._button(i+reports,"%02d     %s" % [i+1,slot_name],first_slot+i*step,645.,step,"",28)
	if menu.cursor < reports:
		var incident: Dictionary = Cases.REPORTS[menu.cursor]
		menu._txt(incident.source,759.,339.,22,menu.GOLD,menu.SEMI)
		menu._txt(incident.title,759.,418.,59,menu.PAPER,menu.TALL)
		_paragraph(menu,incident.summary,484.,30,menu.PAPER)
		menu._rule(759.,636.,783.,Color(menu.PAPER,.3))
		menu._txt("ADAPTAÇÃO PARA O JOGO",759.,690.,21,menu.GOLD,menu.SEMI)
		_paragraph(menu,incident.difference,746.,27,menu.DIM)
	else:
		var selected: int = menu.cursor-reports
		var example: Dictionary = menu.s.cases.edit(selected)
		menu._txt("EDITOR",759.,339.,22,menu.GOLD,menu.SEMI)
		menu._txt("Cenário %02d" % (selected+1),759.,418.,59,menu.PAPER,menu.TALL)
		_paragraph(menu,"Escolha o local, as condições de voo e até três eventos. Salve o cenário para repetir a mesma emergência.",484.,30,menu.PAPER)
		menu._rule(759.,636.,778.,Color(menu.PAPER,.3))
		menu._txt("POSIÇÃO INICIAL",759.,690.,21,menu.GOLD,menu.SEMI)
		menu._txt("%s    /    %d m    /    %d kt" % [Cases.ORIGINS[example.origin],int(example.height),int(example.speed)],
			759.,755.,31,menu.PAPER,menu.SEMI)
		menu._txt("Proa %03d°    •    %s" % [int(example.heading),Sortie.WEATHER[example.weather]],759.,805.,27,menu.DIM)


func _paragraph(menu,words: String,y: float,px: int,color: Color) -> void:
	menu.draw_multiline_string(menu.REG,Vector2(menu.left+759.,menu.top+y),words,HORIZONTAL_ALIGNMENT_LEFT,788.,px,4,color)


func editor(menu) -> void:
	menu._heading("Cenário %02d" % (slot+1),"EDITOR DE EMERGÊNCIAS")
	var values := [Cases.ORIGINS[draft.origin],"%d m" % int(draft.height),"%d kt" % int(draft.speed),
		"%03d°" % int(draft.heading),"%d litros" % int(draft.fuel), Sortie.WEATHER[draft.weather],"%+d m/s" % int(draft.wind)]
	for ev in draft.events:
		var id := StringName(ev[1])
		values.append(Cases.TRANSIENT.get(id,Sortie.NAMES.get(id,"Nenhum")))
		values.append("%d s" % int(ev[0]) if id != &"" else "—")
	values.append("")
	menu._txt("INÍCIO DO VOO",0,333,20,menu.GOLD,menu.SEMI)
	menu._txt("TEMPO DESDE O INÍCIO",854,333,20,menu.GOLD,menu.SEMI)
	var old: float = menu.left
	for i in ROWS.size():
		if i==7: menu.left += 854.
		menu._button(i,ROWS[i],357+(i%7)*70,775.,70.,values[i],26)
	menu.left = old
	if error.is_empty():
		menu._txt("Os eventos são aplicados em ordem de tempo. Voltar descarta as alterações.",0.,893.,23,menu.DIM)
	else: menu._txt(error,0.,893.,23,menu.GOLD)
