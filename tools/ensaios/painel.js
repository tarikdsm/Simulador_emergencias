// SPDX-License-Identifier: GPL-3.0-only
const $ = id => document.getElementById(id);
const source = JSON.parse($("source").textContent);
$("source").remove();
const plot = $("plot"), ctx = plot.getContext("2d");
const colors = ["#8cddc7","#ffb454","#92baff","#ef91aa","#e7db9a"];
const panels = { flights:"Voos", cuts:"Túnel de vento", bench:"Balança" };
const chosen = {flights:"mergulho", cuts:"asa-50cm", bench:"polar-asa"};
const guides = {
  "polar-asa":"O furo de 50 cm fica na asa esquerda. Compare a sustentação com a da asa íntegra no mesmo vento e veja como muda o momento de rolagem.",
  "polar-decolagem":"A 31 m/s, o avião está a 1,8 m do solo. Compare a montagem de decolagem com 10° de flaps e a mesma aeronave com os flaps recolhidos.",
  "polar-pouso":"O vento de aproximação é de 32 m/s. Compare a sustentação e o arrasto com os flaps a 30° e com eles recolhidos.",
  jatos:"Dois turbojatos iguais recebem o mesmo vento. A ignição do direito é desligada por quatro segundos. Confira o empuxo e o momento de guinada.",
  "corte-voo":"Aos 10 s de Fumaça na cabine, o motor é copiado para o túnel. Fechamos a válvula no primeiro passo. Quanto tempo demora até a chama se apagar?",
  linha:"O combustível vaza sobre o escape aquecido. Veja quanto tempo leva para surgir a chama e por que ela persiste após o fechamento da válvula.",
  "perfil-asa":"A sonda cruza a asa de uma borda do furo à outra. No centro da abertura, o escoamento aponta para cima. A área sombreada fica dentro da chapa.",
  mergulho:"A velocidade horizontal quase zera no mergulho. Compare as três curvas para ver para onde o avião ainda se move.",
  queda:"O piloto perde a consciência após uma sequência de choques. Compare o primeiro ferimento, o pico e o instante em que ele volta a responder.",
  fumaca:"Da ruptura da linha ao desmaio, acompanhe a entrada de fumaça e o aquecimento da cabine. Confira a pressão parcial de O₂ no instante do desmaio.",
  pedra:"A mesma perfuração de Impactos sucessivos termina aqui em pouso. Observe a carga no piloto durante o toque.",
  integra:"A chapa ocupa uma área antes aberta no outro ensaio. Compare as duas asas no mesmo vento de 42 m/s.",
  "asa-50cm":"O fluxo sobe pela abertura da asa esquerda. Desloque o corte para os lados até encontrar a superfície íntegra.",
  "asa-30mm":"A grade está ampliada ao redor do furo de 30 mm. Compare a vazão com a da abertura de 50 cm sob o mesmo vento.",
  helice:"A hélice empurra o ar. Na seção frontal, compare a velocidade vertical de um lado e do outro do eixo. O vento de frente é de 54 m/s.",
  molinete:"Com a ignição cortada, o mesmo vento mantém as pás em rotação. Observe a mudança no sentido do giro do ar.",
  escape:"O jato acelera o ar atrás do motor. Mude para o corte frontal para ver o perfil de velocidade na saída.",
  admissao:"A mira começa 15 mm à frente da tomada de ar. Mova o corte até a entrada do turbojato e compare com a saída."
};
let dataset, area, sample, reader, width, height;
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const fmtCache = new Map();
function fmt(value, digits=2, signed=false) {
  if (!Number.isFinite(value)) return "—";
  if (!fmtCache.has(digits)) fmtCache.set(digits, new Intl.NumberFormat("pt-BR", {
    minimumFractionDigits:digits, maximumFractionDigits:digits
  }));
  if (Math.abs(value) < .5 * 10**-digits) value=0;
  return (signed && value>0 ? "+" : "")+fmtCache.get(digits).format(value).replace("-","−");
}
function node(tag, label="", name="") {
  const element=document.createElement(tag);
  element.textContent=label;
  if (name) element.className=name;
  return element;
}
function press(button, active) { button.setAttribute("aria-pressed", String(active)); }
function button(parent, label, run) {
  const el=node("button",label);
  el.onclick=run;
  parent.append(el);
  return el;
}
function nav(parent, items, selected, activate) {
  parent.replaceChildren();
  for (const [id, label] of Object.entries(items)) {
    const el=button(parent,label,()=>activate(id));
    el.dataset.choice=id;
    press(el,selected===id);
  }
}
function highlight(parent, selected) {
  for (const el of parent.children) press(el,el.dataset.choice===selected);
}
function options(select, items, selected) {
  select.replaceChildren();
  for (const [value,label] of Object.entries(items)) {
    const el=node("option",label);
    el.value=value;
    select.append(el);
  }
  select.value=selected;
}
function dropdown(parent, label, items, selected, activate) {
  const el=node("select");
  el.setAttribute("aria-label",label);
  options(el,items,selected);
  el.onchange=()=>activate(el.value);
  parent.append(el);
  return el;
}
function readings(metrics) {
  const strip=$("readings");
  if (strip.children.length!==metrics.length) {
    strip.replaceChildren();
    for (const [index] of metrics.entries()) {
      const el=node("div","","metric");
      el.style.setProperty("--color",colors[index]);
      el.append(node("small"),node("strong"),node("span"));
      strip.append(el);
    }
  }
  metrics.forEach((values,i)=>values.forEach((val,j)=>{
    const el=strip.children[i].children[j];
    if (val!==el.textContent) el.textContent=val;
  }));
}
function row(label, result, type="", parent=$("details")) {
  const line=node("div","","line "+type);
  line.append(node("div",label),node("b",result));
  parent.append(line);
}
function note(text, alert=false) {
  $("details").append(node("p",text,"note"+(alert?" alert":"")));
}
function side(instant, tick, value, unit="") {
  $("instant").textContent=instant;
  $("tick").textContent=tick;
  $("focus").replaceChildren(value,node("span",unit));
  $("details").replaceChildren();
}
function slider(pos, max, label, text) {
  const input=$("position");
  input.max=max;
  input.value=pos;
  input.setAttribute("aria-label",label);
  input.setAttribute("aria-valuetext",text);
  $("slider-label").textContent=label;
  $("minus").disabled=pos<=0;
  $("plus").disabled=pos>=max;
}
function line(x1,y1,x2,y2,color,w=1) {
  ctx.strokeStyle=color;
  ctx.lineWidth=w;
  ctx.beginPath(); ctx.moveTo(x1,y1); ctx.lineTo(x2,y2); ctx.stroke();
}
function textAt(x,y,value,color="#adc6ce",align="center",size=12) {
  ctx.fillStyle=color;
  ctx.font=size+"px Segoe UI, sans-serif";
  ctx.textAlign=align;
  ctx.textBaseline="middle";
  ctx.fillText(value,x,y);
}
function draw() {
  const rect=plot.getBoundingClientRect(), dpr=Math.min(devicePixelRatio||1,3);
  width=rect.width; height=rect.height;
  if (width<10 || height<10) return;
  const w=Math.round(width*dpr), h=Math.round(height*dpr);
  if (plot.width!==w || plot.height!==h) { plot.width=w; plot.height=h; }
  ctx.setTransform(w/width,0,0,h/height,0,0);
  ctx.clearRect(0,0,width,height);
  reader.paint();
}
function decode(data) {
  const binary=atob(data);
  const bytes=new Uint8Array(binary.length);
  for (let i=0; i<bytes.length; ++i) bytes[i]=binary.charCodeAt(i);
  return bytes;
}
function unpack(data) {
  for (const [key, field] of Object.entries(data.fields)) {
    if (typeof field!=="string") continue;
    const raw=decode(field);
    data.fields[key]=key.startsWith("ar_")||key==="ar"?raw:new Float32Array(raw.buffer);
  }
  return data;
}
function show(kind,id) {
  area=kind; sample=chosen[kind]=id;
  const entries=source[area], ids=Object.keys(entries), wind=area==="cuts";
  dataset=entries[id];
  if (dataset.csv) {
    const record=csvData(dataset.csv);
    Object.assign(dataset,record.data);
    delete dataset.csv;
  }
  if (area!=="bench") unpack(dataset);
  if (dataset.pair) dataset.prior=unpack(entries[dataset.pair]);
  document.body.classList.toggle("wind",wind);
  $("notice").hidden=true;
  $("timeline").hidden=wind||area==="bench"&&dataset.type!=="series";
  $("controls").hidden=false;
  for (const id of ["option","actions","detail-controls"]) $(id).replaceChildren();
  highlight($("modes"),area);
  options($("example"),Object.fromEntries(ids.map(k=>[k,entries[k].title])),id);
  const prefix=wind?"Túnel":area==="bench"?({series:"Série",polar:"Curvas",profile:"Perfil"})[dataset.type]:"Caixa-preta";
  $("counter").textContent=prefix+"   /   "+String(ids.indexOf(id)+1).padStart(2,"0")+" de "+String(ids.length).padStart(2,"0");
  $("guide").textContent=dataset.guide || guides[id];
  reader=wind?new Wind(dataset):area==="bench"?new Balance(dataset):new Flight(dataset);
  reader.setup();
  reader.update();
}
function start() {
  nav($("modes"),panels,"flights",kind=>{if (kind!==area) show(kind,chosen[kind]);});
  $("example").onchange=e=>show(area,e.target.value);
  for (const [id,inc] of [["prev",-1],["next",1]]) $(id).onclick=()=>{
    const ids=Object.keys(source[area]);
    show(area,ids[(ids.indexOf(sample)+inc+ids.length)%ids.length]);
  };
  $("open").onclick=()=>$("files").click();
  $("files").onchange=loadFiles;
  $("position").oninput=e=>reader.move(+e.target.value);
  $("plus").onclick=()=>reader.step(1);
  $("minus").onclick=()=>reader.step(-1);
  $("reset").onclick=()=>reader.reset();
  function point(e) {
    const r=plot.getBoundingClientRect();
    reader.point(e.clientX-r.x,e.clientY-r.y);
  }
  plot.onpointerdown=e=>{
    if (!e.isPrimary || e.button!==0) return;
    plot.setPointerCapture(e.pointerId);
    point(e);
  };
  plot.onpointermove=e=>{ if (plot.hasPointerCapture(e.pointerId)) point(e); };
  document.addEventListener("keydown",e=>{
    if (e.altKey||e.ctrlKey||e.metaKey) return;
    if (e.target.matches("select,input,summary") && !/^[qe]$/i.test(e.key)) return;
    if (reader.key(e.key,e.shiftKey)) e.preventDefault();
  });
  show("flights",chosen.flights);
  new ResizeObserver(draw).observe(plot);
}
