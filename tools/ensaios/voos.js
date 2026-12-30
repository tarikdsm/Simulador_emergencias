// SPDX-License-Identifier: GPL-3.0-only
const regions={cabeca:"Cabeça", pescoco:"Pescoço", torax:"Tórax", pelve:"Pelve", pe_esquerdo:"Pé esquerdo", pe_direito:"Pé direito"};
const states=["Normal","Sob estresse","Ferido","Inconsciente","Morto"];
const causes=["","Carga sustentada","Impacto","Falta de O₂","Fumaça","Calor","Submersão","Frio"];
const exposures=["indice_cabeca","torax_25ms_g","trauma","sobrecarga","privacao_o2","dose_fumaca",
  "imersao_s","dose_frio","exposicao_s","inconsciente_s","mascara_eventos",...Object.keys(regions).map(k=>k+"_dose_termica")];
const flags=["Carga sustentada","Trauma por impacto","Queimadura","O₂ reduzido","Exposição à fumaça",
  "Submersão","Desmaio","Recuperação da consciência","Morte","Exposição ao frio"];
const pulseAreas=["","Cabeça","Pescoço","Tórax","Pelve"];
const pulseFields=["pulso_impacto","pulso_regiao","pulso_janela_ms"];
const localSensors=["result","axes","temp","thermal"];
const trimTime=i=>fmt(i/120,3)+" s";
const sumTerms={transversal:"Ar transversal",paralela:"Ar paralelo",helice:"Hélice",apoio:"Apoios",outros:"Outros"};
const extraTerms={externo:"Evento externo",massa:"Massa",choque:"Choque",troca_cg:"Centro de massa",separacao:"Separação",residuo:"Resíduo"};
const vec=(f,key,suffix,i)=>Math.hypot(...["x","y","z"].map(axis=>f[key+axis+suffix][i]));
const biggest=values=>values.reduce((best,v,i)=>Number.isFinite(v)&&(!Number.isFinite(values[best])||v>values[best])?i:best,0);
function burnSites(mask) {
  const names=["na cabeça","no pescoço","no tórax","na pelve","no pé esquerdo","no pé direito"];
  const sites=names.filter((_,i)=>mask&(1<<i));
  if ((mask&48)===48) sites.splice(-2,2,"nos dois pés");
  return sites.length>1?sites.slice(0,-1).join(", ")+" e "+sites.at(-1):sites[0];
}
class Flight extends CurveView {
  constructor(data) {
    super();
    this.data=data;
    this.f=data.fields;
    this.count=data.n;
    this.first=data.first;
    this.force=!!this.f.horizontal_ms;
    this.pilot=!!this.f.estado_id;
    this.idx=data.cursor??this.count-1;
    this.pin=data.pin??0;
    this.jumps=data.jumps;
    this.doses=!!this.f.trauma;
    this.tab=({fumaca:"cabin",queda:"body"})[sample] || (this.force?"track":"body");
    this.part=sample==="queda"?"pescoco":"cabeca";
    this.case="temp";
    this.sensor="result";
    this.engine="heat";
    this.prefix={};
    this.expanded=false;
    if (this.force) this.prepareForces();
    if (this.pilot) {
      for (const key in regions) this.f[key+"_g"]=Float32Array.from({length:this.count},(_,i)=>vec(this.f,key+"_","_g",i));
      this.f.pescoco_n=Float32Array.from({length:this.count},(_,i)=>vec(this.f,"pescoco_f","_n",i));
    }
    this.events=this.occurrences();
    this.zoom=sample==="queda" ? 240 : 0;
    this.begin=0;
    this.window();
  }
  prepareForces() {
    for (const key of [...Object.keys(sumTerms),...Object.keys(extraTerms)]) {
      const values=this.f["dh_"+key+"_ms"], prefix=new Float64Array(this.count);
      for (let i=1;i<this.count;++i) prefix[i]=prefix[i-1]+values[i];
      this.prefix[key]=prefix;
    }
    this.f.shock=Float32Array.from({length:this.count},(_,i)=>vec(this.f,"dv_choque_","_ms",i));
  }
  occurrences() {
    const list=new Map(), f=this.f;
    const add=(i,label)=>{
      if (!list.has(i)) list.set(i,new Set());
      list.get(i).add(label);
    };
    add(0,"Início");
    add(this.count-1,"Fim");
    for (const [tick,mark] of this.data.contacts||[]) add(tick-this.first,mark);
    for (const [i,label] of this.jumps||[]) add(i,label);
    if (this.pilot) add(biggest(f.torax_g),"Maior carga no tórax");
    for (let i=1;i<this.count;++i) {
      if (this.pilot) {
        if (f.estado_id[i]!==f.estado_id[i-1]) add(i,states[f.estado_id[i]]+(f.causa_id[i]?" · "+causes[f.causa_id[i]]:""));
        if (this.doses) {
          const changes=f.mascara_eventos[i]&~f.mascara_eventos[i-1];
          if (changes) flags.forEach((label,key)=>{if (changes&(1<<key)) add(i,label);});
        }
        const burns=f.mascara_queimaduras[i]&~f.mascara_queimaduras[i-1];
        if (burns) add(i,"Queimadura · "+this.affected(burns));
      }
      if (!this.force) continue;
      for (const [key,on,off] of [["chama","Ignição","Fim da dissipação"],["linha_l_s","Vazamento","Vazão cessou"],
          ["em_estol","Aviso de estol","Fim do aviso"],["no_solo","Contato com o solo",""],["acidente","Acidente",""]]) {
        if (f[key][i]>0 && !f[key][i-1]) add(i,on);
        if (off && f[key][i-1]>0 && !f[key][i]) add(i,off);
      }
      if (f.mascara_separacoes[i]) add(i,"Separação de peça");
    }
    return [...list.entries()].sort((a,b)=>a[0]-b[0]).map(([idx,labels])=>{
      const group=[...labels];
      const event=this.jumps?.find(([t])=>t===idx);
      const primary=event?event[1]:group[0];
      return [idx,primary,group.join(" / ")];
    });
  }
  affected(mask) {return Object.values(regions).filter((_,i)=>mask&(1<<i)).join(", ");}
  setup() {
    const tabs={};
    if (this.force) Object.assign(tabs,{track:"Trajetória",forces:"Forças"});
    if (this.pilot) Object.assign(tabs,{body:"Piloto",cabin:"Cabine"});
    if (this.force) tabs.engine="Motor";
    nav($("channels"),tabs,this.tab,id=>this.switchTab(id));
    this.eventsUI();
    dropdown($("detail-controls"),"Janela de tempo",{"0":"Voo completo","1200":"Janela de 10 s","240":"Janela de 2 s","60":"Janela de 0,5 s"},this.zoom,value=>{
      this.zoom=Number(value);
      this.window();
      this.update();
    });
    button($("detail-controls"),"−1 s",()=>this.step(-120));
    button($("detail-controls"),"+1 s",()=>this.step(120));
    $("reset").textContent="Ir à marca";
    if (this.force) button($("detail-controls"),"Marcar aqui",()=>{
      this.pin=this.idx;
      this.update();
    });
    if (!this.force) $("reset").textContent="Início";
    $("help").textContent="Clique ou arraste no gráfico. As setas ← e → avançam um passo de 1/120 s. Use Shift para percorrer um segundo.";
    this.configure();
  }
  jump(i) {
    if (sample==="queda" && this.tab==="body" && localSensors.includes(this.sensor)) {
      if (i===biggest(this.f.torax_g)) this.part="torax";
      else if (i===this.data.cursor) this.part="pescoco";
      this.configure();
    }
    this.move(i,true);
  }
  switchTab(id) {
    this.tab=id;
    highlight($("channels"),id);
    this.configure();
    this.update();
  }
  configure() {
    const tray=$("option"), actions=$("actions");
    tray.replaceChildren(); actions.replaceChildren();
    const choose=(label,items,field)=>dropdown(tray,label,items,this[field],value=>{this[field]=value;this.update();});
    if (this.tab==="body") {
      if (localSensors.includes(this.sensor)) choose("Região",regions,"part");
      const readings={result:"Carga em g",axes:"Três eixos",temp:"Temperatura"};
      if (this.doses) Object.assign(readings,{thermal:"Dose térmica",trauma:"Trauma por impacto",
        head:"Índice da cabeça",chest:"Tórax em 25 ms",load:"Carga sustentada"});
      Object.assign(readings,{neck:"Força no pescoço",moment:"Momento no pescoço"});
      dropdown(tray,"Medição",readings,this.sensor,value=>{
        this.sensor=value;
        this.configure();
        tray.lastElementChild.focus({preventScroll:true});
        this.update();
      });
      button(actions,localSensors.includes(this.sensor)?"Ir ao pico da região":"Ir ao pico da leitura",()=>{
        const key=this.sensor==="axes"?this.part+"_g":this.curves[0].key;
        this.move(biggest(this.f[key]),true);
      });
    }
    if (this.tab==="cabin") {
      const readings={temp:"Temperatura",air:"Pressão e O₂",smoke:"Fumaça",heat:"Radiação térmica"};
      if (this.doses) Object.assign(readings,{stress:"Doses acumuladas",times:"Tempo de exposição"});
      choose("Grandeza da cabine",readings,"case");
    }
    if (this.tab==="engine") choose("Grandeza do motor",{heat:"Escape",line:"Vazamento",fire:"Indicador de chama",rpm:"Rotação",fuel:"Combustível"},"engine");
    if (this.tab==="track") button(actions,"Ver forças do trecho",()=>this.switchTab("forces"));
    if (this.tab==="forces") button(actions,"Voltar à trajetória",()=>this.switchTab("track"));
    if (this.tab==="engine"&&this.pilot) button(actions,"Ver exposição na cabine",()=>this.switchTab("cabin"));
    if (this.tab==="cabin") button(actions,"Ver sensores do piloto",()=>this.switchTab("body"));
    if (this.tab==="track" || this.tab==="forces") tray.append(node("span","Em relação ao solo · m/s","muted"));
  }
  series() {
    const part=this.part;
    const temp=(key,label)=>[key,label,"°C",1,1,-273.15];
    if (this.tab==="track" || this.tab==="forces") return [
      ["horizontal_ms","Horizontal","m/s",3],["vy_ms","Vertical","m/s",2],["rapidez_ms","Rapidez total","m/s",2]];
    if (this.tab==="body") {
      if (this.sensor==="axes") return ["x","y","z"].map(k=>[part+"_"+k+"_g","Eixo "+k.toUpperCase(),"g",2]);
      if (this.sensor==="temp") return [temp(part+"_k",regions[part]),temp("cabine_k","Ar da cabine")];
      if (this.sensor==="thermal") return [[part+"_dose_termica",regions[part],"índice",3]];
      if (this.sensor==="trauma") {
        const last=["trauma","Máximo até aqui","índice",3];
        return this.f.pulso_impacto?[["pulso_impacto","Pulso atual","índice",4],last]:[last];
      }
      if (this.sensor==="head") return [["indice_cabeca","Índice máximo","",2]];
      if (this.sensor==="chest") return [["torax_25ms_g","Pico em 25 ms","g",2],["torax_g","Carga no tórax","g",2]];
      if (this.sensor==="load") return [["sobrecarga","Carga sustentada","índice",3]];
      if (this.sensor==="neck") return [["pescoco_n","Força resultante","N",2]];
      if (this.sensor==="moment") return [["pescoco_momento_nm","Momento","N·m",2]];
      const parts=[part,...["torax","cabeca","pescoco"].filter(k=>k!==part)].slice(0,3);
      return parts.map(k=>[k+"_g",regions[k],"g",2]);
    }
    if (this.tab==="cabin") return ({
      temp:[temp("cabine_k","Ar da cabine"),temp(this.part+"_k",regions[this.part])],
      air:[["cabine_pa","Pressão total","kPa",2,.001],["oxigenio_pa","O₂ parcial","kPa",2,.001]],
      stress:[["dose_fumaca","Fumaça","índice",3],["privacao_o2","Falta de O₂","índice",3],["dose_frio","Frio","índice",3]],
      times:[["exposicao_s","Exposição","s",3],["inconsciente_s","Desmaiado","s",3],["imersao_s","Submersão","s",3]],
      smoke:[["fumaca_mg_m3","Fumaça","mg/m³",2]],heat:[["radiacao_w_m2","Radiação","W/m²",1]]
    })[this.case];
    return [({
      heat:temp("escape_k","Metal do escape"),line:["linha_l_s","Vazamento","mL/s",2,1000],
      fire:["chama","Indicador de chama","%",1,100],rpm:["rpm","Rotação","rpm",0],fuel:["tanque_l","Combustível","L",3]
    })[this.engine]];
  }
  update() {
    const i=this.idx, f=this.f, tick=this.first+i;
    this.curves=this.series().map(([key,title,unit,digits,scale=1,offset=0])=>({key,title,unit,digits,scale,offset}));
    this.updateStrip(i,trimTime(tick));
    this.updateEvents(i);
    slider(i,this.count-1,"Tempo",trimTime(tick));
    side("Instante","Passo "+fmt(tick,0),fmt(tick/120,3),"s");
    if (this.tab==="track"||this.tab==="forces") this.motion();
    else if (this.tab==="engine") this.motor();
    else this.occupant();
    if (this.data.contacts) {
      const contact=this.data.contacts.findLast(([s])=>s<=tick);
      if (contact && tick-contact[0]<=180) note(trimTime(contact[0])+"  ·  "+contact[1],true);
    }
    draw();
  }
  motion() {
    const f=this.f, a=Math.min(this.pin,this.idx), b=Math.max(this.pin,this.idx);
    const ms=x=>fmt(x,2,true)+" m/s";
    row("Marcação",trimTime(this.first+this.pin),"hot");
    row("Variação horizontal",ms(f.horizontal_ms[b]-f.horizontal_ms[a]),"em");
    if (this.tab==="track") {
      const v1=f.rapidez_ms[a], v2=f.rapidez_ms[b];
      const c1=v1?f.horizontal_ms[a]/v1:v2?f.horizontal_ms[b]/v2:0;
      const c2=v2?f.horizontal_ms[b]/v2:c1;
      row("Pela rapidez",ms(.5*(c1+c2)*(v2-v1)));
      row("Pela inclinação",ms(.5*(v1+v2)*(c2-c1)));
      const i=this.idx;
      row("Trajetória agora",f.rapidez_ms[i]?fmt(f.trajetoria_rad[i]*180/Math.PI,3)+"°":"—");
      row("Carga contínua em Y",fmt(f.carga_continua_y_g[i],2)+" g");
      if (this.pilot) row("Piloto",states[f.estado_id[i]],f.estado_id[i]?"hot":"em");
    } else {
      for (const key in sumTerms) row(sumTerms[key],ms(this.prefix[key][b]-this.prefix[key][a]));
      const sub=node("details");
      sub.append(node("summary","Detalhar outros efeitos"));
      sub.open=this.expanded;
      sub.ontoggle=()=>{ if (sub.isConnected) this.expanded=sub.open; };
      for (const key in extraTerms) row(extraTerms[key],fmt(this.prefix[key][b]-this.prefix[key][a],6,true)+" m/s","",sub);
      if (Number.isFinite(f.shock[this.idx])) row("Δv do choque agora",fmt(f.shock[this.idx],3)+" m/s","hot",sub);
      $("details").append(sub);
    }
    if (a===b) note("Mova o cursor para escolher o outro extremo do trecho.");
    else note("De "+trimTime(this.first+a)+" a "+trimTime(this.first+b)+". "+(this.tab==="track"?
      "A trajetória é medida em relação à horizontal.":"Cada parcela indica quanto o efeito alterou a velocidade horizontal."));
  }
  motor() {
    const f=this.f, i=this.idx;
    row("Rotação",fmt(f.rpm[i],0)+" rpm");
    row("Tanque",fmt(f.tanque_l[i],3)+" L");
    row("Metal do escape",fmt(f.escape_k[i]-273.15,1)+" °C");
    row("Vazamento na linha",fmt(f.linha_l_s[i]*1000,2)+" mL/s",f.linha_l_s[i]?"hot":"");
    row("Intensidade da chama",fmt(f.chama[i]*100,1)+" %",f.chama[i]?"hot":"");
    if (this.pilot) row("Fumaça na cabine",fmt(f.fumaca_mg_m3[i],1)+" mg/m³");
    note("A ignição depende da película de combustível sobre o escape, do ar disponível, da temperatura do metal e do tempo de exposição. O indicador decai por alguns instantes após a queima.");
  }
  occupant() {
    const f=this.f,i=this.idx;
    row("Piloto",states[f.estado_id[i]],f.estado_id[i]?"hot":"em");
    if (f.causa_id[i]) row("Causa",causes[f.causa_id[i]],"hot");
    if (this.tab==="body") {
      const key=this.part;
      if (localSensors.includes(this.sensor)) {
        row(regions[key]+" · carga",fmt(f[key+"_g"][i])+" g");
        row("Superfície",fmt(f[key+"_k"][i]-273.15,1)+" °C");
      } else if (this.sensor==="trauma" && f.pulso_impacto) {
        const part=pulseAreas[f.pulso_regiao[i]];
        row("Região dominante",part||"—",part?"em":"");
        row("Janela do pulso",part?fmt(f.pulso_janela_ms[i],2)+" ms":"—");
        row("Tempo inconsciente",fmt(f.inconsciente_s[i],3)+" s");
      } else if (["head","trauma","chest"].includes(this.sensor)) {
        row("Índice da cabeça",fmt(f.indice_cabeca[i],2));
        row("Pico no tórax · 25 ms",fmt(f.torax_25ms_g[i],2)+" g");
        row("Trauma máximo",fmt(f.trauma[i],3));
      } else if (this.doses) {
        row("Carga no tórax · Y",fmt(f.torax_y_g[i],2)+" g");
        row("Tempo inconsciente",fmt(f.inconsciente_s[i],3)+" s");
      }
      if (this.sensor==="thermal"||this.sensor==="temp"&&this.doses) {
        row("Dose térmica",fmt(f[key+"_dose_termica"][i],3));
        row("Queimadura local",f.mascara_queimaduras[i]&(1<<Object.keys(regions).indexOf(key))?"Sim":"Não");
      } else {
        row("Força no pescoço",fmt(f.pescoco_n[i],1)+" N");
        row("Momento no pescoço",fmt(f.pescoco_momento_nm[i],1)+" N·m");
      }
      row("Desmaios",fmt(f.desmaios[i],0));
    } else {
      row("Ar da cabine",fmt(f.cabine_k[i]-273.15,1)+" °C");
      row("Pressão",fmt(f.cabine_pa[i]*.001,2)+" kPa");
      row("Pressão parcial de O₂",fmt(f.oxigenio_pa[i]*.001,2)+" kPa");
      row("Fumaça",fmt(f.fumaca_mg_m3[i],1)+" mg/m³");
      row("Calor incidente",fmt(f.radiacao_w_m2[i],1)+" W/m²");
    }
    if (f.mascara_queimaduras[i]) note("Queimaduras "+burnSites(f.mascara_queimaduras[i])+".",true);
    if (this.tab==="body") {
      const hint={
        load:"O índice de carga sustentada considera a intensidade e a duração da aceleração no eixo Y do tórax.",
        head:"O maior pulso da cabeça usa até quatro passos de simulação. O registro mantém o máximo anterior.",
        trauma:f.pulso_impacto?"O pulso compara cabeça, pescoço, tórax e pelve. A região dominante tem o maior índice agora. O máximo conserva o impacto mais intenso até este passo.":"Este índice guarda o impacto mais intenso até o instante selecionado. O jogo considera cabeça, pescoço, tórax e pelve.",
        chest:"O pico reúne três passos consecutivos. A segunda curva mostra a carga naquele instante.",
        thermal:"A dose cresce com o tempo e o aquecimento da região. Ao chegar a 1, o jogo registra uma queimadura.",
        neck:"A força estimada corresponde ao esforço para acelerar a cabeça e inclui os três eixos.",
        moment:"O braço entre o pescoço e a cabeça transforma parte da força em momento."
      }[this.sensor];
      if (hint) note(hint);
      else if (!f.mascara_queimaduras[i]) note("Carga filtrada no corpo. X aponta para a direita, Y para cima e Z para a cauda.");
    } else if (this.case==="stress") note("Os índices de exposição do jogo evoluem a cada passo. Ao atingir 1, qualquer um deles pode causar desmaio.");
    else if (this.case==="times") note("O tempo de exposição crítica diminui durante a recuperação. O tempo inconsciente soma os episódios.");
  }
}
