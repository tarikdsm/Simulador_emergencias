// SPDX-License-Identifier: GPL-3.0-only
// CSV do túnel. Grupos de leitura da balança, dos dois jatos e da sonda.
// Cada grandeza tem nome, unidade, precisão e conversão opcional para a tela.
const degrees=180/Math.PI;
const quantities={
  lift_n:["Sustentação","N",1],drag_n:["Arrasto","N",1],side_n:["Força lateral","N",1],
  thrust_n:["Tração axial","N",1],vertical_n:["Saldo vertical","N",1],
  mz_nm:["Rolagem","N·m",1,-1],mx_nm:["Arfagem","N·m",1],my_nm:["Guinada","N·m",1,-1],
  cl:["Sustentação · CL","",4],cd:["Arrasto · CD","",4],cm:["Arfagem · Cm","",4],ratio:["Sustentação / arrasto","",2],
  dp_pa:["Diferença de pressão","Pa",1],flow_m3s:["Vazão no furo","m³/s",3],hole_d:["Diâmetro","cm",1,100],
  lost_lift_n:["Perda local de sustentação","N",1],extra_drag_n:["Arrasto adicional","N",1],
  speed:["Velocidade","m/s",2],alpha:["Ângulo de ataque","°",2,degrees],beta:["Derrapagem","°",2,degrees],
  pressure_pa:["Pressão","kPa",3,.001],temperature_k:["Temperatura","°C",2,1,-273.15],
  rho:["Densidade","kg/m³",4],q_pa:["Pressão dinâmica","Pa",1],gravity:["Gravidade","m/s²",3],
  mach:["Mach","",4],flap_rad:["Flaps","°",1,degrees],aileron:["Ailerons","%",1,100],
  rudder:["Leme","%",1,100],elevator:["Profundor","%",1,100],
  throttle:["Manete","%",1,100],rpm:["Rotação","rpm",0],shaft_w:["Potência no eixo","kW",2,.001],
  shaft_nm:["Torque no eixo","N·m",2],blades_nm:["Torque das pás","N·m",2],wake_ms:["Indução na hélice","m/s",2],
  exhaust_k:["Metal do escape","°C",1,1,-273.15],fire:["Indicador de chama","%",1,100],combustion:["Chama ativa","%",1,100],
  film_kg:["Película","g",3,1000],line_lps:["Vazamento","mL/s",2,1000],engine_damage:["Dano ao motor","%",1,100],
  prop_damage:["Dano à hélice","%",1,100],ignition_s:["Tempo efetivo de ignição","ms",1,1000],
  jet1_n:["Empuxo líquido","N",2],jet1_n1:["Rotação relativa","%",1,100],jet1_gross_n:["Empuxo bruto","N",2],
  jet1_ram_n:["Arrasto de admissão","N",2],jet1_pressure_n:["Parcela de pressão","N",2],jet1_air_kgs:["Vazão de ar","kg/s",3],
  jet1_fuel_kgs:["Combustível","g/s",3,1000],jet1_exit_ms:["Saída dos gases","m/s",1],
  jet1_exit_k:["Temperatura de saída","°C",1,1,-273.15],jet1_exit_pa:["Pressão de saída","kPa",2,.001],
  v_ms:["Rapidez","m/s",2],vx_ms:["Velocidade X","m/s",2],vy_ms:["Velocidade Y","m/s",2],
  vz_ms:["Velocidade Z","m/s",2],q_local_pa:["Pressão dinâmica","Pa",1],rho_local_kg_m3:["Densidade","kg/m³",4]
};
const wingKeys=[];
for (let j=0;j<5;++j) {
  const key="left_"+j+"_lift_n";
  wingKeys.push(key);
  quantities[key]=["Estação "+j+(j===0?" · raiz":j===4?" · ponta":""),"N",1];
}
function otherSide(key) {
  if (key.startsWith("jet1_")) return "jet2_"+key.slice(5);
  if (key.startsWith("left_")) return "right_"+key.slice(5);
  return key==="throttle"?"throttle_r":null;
}
const benchRequired=["drive","generic","wind_set_ms","segment","elevation_rad","azimuth_rad","throttle_r",
  "ignition","ignition_r","valve","elapsed_s","mass_kg","rpm","speed","alpha","rho","pressure_pa",
  "q_pa","lift_n","drag_n","side_n","thrust_n","vertical_n","mx_nm","my_nm","mz_nm",
  "flap_rad","hole_d","cl","cd","cm","fire","film_kg","line_lps","exhaust_k","jet1_n","jet2_n","jet1_n1","jet2_n1"];
const probeRequired=["i","visivel","x_m","y_m","z_m","v_ms","vx_ms","vy_ms","vz_ms","q_local_pa"];
function benchCSV(rows,keys,cols) {
  const type=keys[0]==="amostra"?"polar":keys[0]==="i"?"profile":"series";
  const polar=type==="polar", profile=type==="profile", series=type==="series";
  const has=k=>Object.hasOwn(cols,k);
  const schema=benchRequired.filter(k=>k!=="segment"||series);
  if (profile) schema.push(...probeRequired);
  if (series) schema.push("tick","series_s");
  requireValue(schema.every(has),"O CSV não contém as medidas da balança da alfa 0.3.");
  const groups={base:[],atual:[],varredura:[],varredura_base:[]};
  requireValue(series?rows.length<=14401:profile?rows.length===49:rows.length<=164);
  for (const raw of rows) {
    const parts=raw.split(",");
    requireValue(parts.length===keys.length);
    const group=polar?parts[0]:"varredura";
    requireValue(Object.hasOwn(groups,group));
    groups[group].push(parts);
  }
  const n=groups.varredura.length;
  if (polar) requireValue([61,81].includes(n) && groups.atual.length===1 && groups.base.length<=1 &&
    (!groups.varredura_base.length||(groups.base.length===1&&groups.varredura_base.length===n)),
    "A varredura de ângulos está incompleta.");
  const read=lines=>{
    const f={};
    const channels=new Set([...schema,"motor_origin_s","motor_faults","carried_line","interlock",...Object.keys(quantities),...Object.keys(quantities).map(otherSide).filter(Boolean)]);
    channels.delete("ratio");
    channels.delete("combustion");
    for (const k of channels) if (has(k)) {
      f[k]=Float32Array.from(lines,r=>{
        const s=r[cols[k]];
        if (!s && (["cl","cd","cm"].includes(k) || profile && (probeRequired.slice(5).includes(k)||k==="rho_local_kg_m3"))) return NaN;
        return real(s);
      });
    }
    // Mesmo indicador do painel do jogo. O último passo pode consumir
    // menos do que a intensidade nominal quando acaba a película.
    if (f.ignition_s) f.combustion=Float32Array.from(f.fire,(v,i)=>{
      if (f.ignition_s[i]<Math.fround(.12) || v<=0) return 0;
      const x=Math.max(0,Math.min(1,(f.rho[i]-.22)/.48));
      return Math.min(v,x*x*(3-2*x));
    });
    f.ratio=Float32Array.from(f.lift_n,(v,i)=>f.drag_n[i]>.01?v/f.drag_n[i]:NaN);
    for (let i=0;i<lines.length;++i) {
      requireValue([0,1,2,3].includes(f.drive[i]) && f.rho[i]>0 && f.speed[i]>=0 && f.q_pa[i]>=0);
      for (const key of ["generic","valve","ignition","ignition_r","interlock","carried_line"]) {
        if (f[key]) requireValue(f[key][i]===0||f[key][i]===1,"Estado de controle inválido.");
      }
      if (f.motor_faults) requireValue(Number.isInteger(f.motor_faults[i])&&f.motor_faults[i]>=0&&f.motor_faults[i]<16);
      if (f.q_pa[i]>.01001) requireValue([f.cl[i],f.cd[i],f.cm[i]].every(Number.isFinite),"Coeficientes ausentes com vento.");
      if (series) requireValue(f.tick[i]===i && Number.isInteger(f.segment[i]) && f.segment[i]>=0 &&
        Math.abs(real(lines[i][cols.series_s])-i/120)<1e-7,"O relógio da série não está a 120 Hz.");
    }
    return f;
  };
  const f=read(groups.varredura);
  const data={type,n,fields:f,first:0};
  if (polar) {
    const a=read(groups.atual);
    data.origin=a;
    if (groups.base.length) data.originBase=read(groups.base);
    if (groups.varredura_base.length) data.base=read(groups.varredura_base);
    data.cursor=0;
    for (let i=0;i<n;++i) {
      const value=f.elevation_rad[i];
      requireValue(Math.abs(value*degrees-(n===81?-14+.5*i:-90+3*i))<.0001 &&
        (!data.base||Math.abs(data.base.elevation_rad[i]-value)<1e-6),"Curvas com eixos diferentes.");
      if (Math.abs(a.elevation_rad[0]-value)<Math.abs(a.elevation_rad[0]-f.elevation_rad[data.cursor])) data.cursor=i;
    }
  } else if (profile) {
    const axes=["x_m","y_m","z_m"].filter(k=>f[k][0]!==f[k][n-1]);
    requireValue(axes.length===1,"O perfil precisa seguir um único eixo.");
    data.axis=axes[0];
    const x=f[data.axis], step=(x[n-1]-x[0])/(n-1);
    requireValue(step>0);
    for (let i=0;i<n;++i) {
      requireValue(f.i[i]===i && Math.abs(x[i]-x[0]-step*i)<Math.max(Math.abs(x[i])*1e-6,step*.01) &&
        [0,1].includes(f.visivel[i]),"Perfil irregular.");
      for (const k of probeRequired.slice(5)) requireValue(Number.isFinite(f[k][i])===!!f.visivel[i],"Amostra inválida na sonda.");
      if (f.rho_local_kg_m3) requireValue(f.visivel[i]?f.rho_local_kg_m3[i]>0:!Number.isFinite(f.rho_local_kg_m3[i]));
    }
    data.cursor=(n-1)/2;
  }
  return data;
}

function labEvents(f) {
  const flame=f.combustion||f.fire;
  const marks=[], n=f.segment.length, changed=["ignition","ignition_r","valve"];
  for (let i=0;i<n;i++) {
    const notes=[];
    if (i===0) notes.push(f.carried_line?.[0]?(flame[0]?"Chama trazida do voo":f.fire[0]?"Fumaça residual":"Linha já rompida"):"Início");
    else if (f.segment[i]!==f.segment[i-1]) notes.push("Trecho "+(f.segment[i]+1));
    else if (f.drive[i]!==f.drive[i-1]) notes.push("Troca de motor");
    else {
      for (const key of changed) if (f[key][i]!==f[key][i-1]) {
        if (key==="valve" && f.drive[i]===0) notes.push(f.valve[i]?"Válvula aberta":"Válvula fechada");
        if (key==="ignition_r" && f.drive[i]===2) notes.push(f.ignition_r[i]?"Religa jato D":"Corte do jato D");
        if (key==="ignition") notes.push(f.ignition[i]?"Ignição ligada":"Ignição desligada");
      }
      if (f.interlock?.[i] && !f.interlock[i-1]) notes.push("Proteção da bancada");
      if (f.line_lps[i]>0 && !f.line_lps[i-1]) notes.push("Vazamento");
      if (flame[i]>0 && !flame[i-1]) notes.push("Surgem chamas");
      if (flame[i-1]>0 && !flame[i] && f.combustion) notes.push("Fim da queima");
      if (f.fire[i-1]>0 && !f.fire[i]) notes.push("Fim da dissipação");
      if (f.hole_d[i]>0 && !f.hole_d[i-1]) notes.push("Abertura na asa");
      if (f.hole_d[i-1]>0 && !f.hole_d[i]) notes.push("Asa íntegra");
    }
    if (i===n-1) notes.push("Fim");
    if (notes.length) marks.push([i,notes[0],notes.join(" / ")]);
  }
  return marks;
}
function extreme(values,scale=1,choice=1) {
  let best=-Infinity, pos=-1;
  for (let i=0;i<values.length;i++) {
    const v=choice?choice*values[i]*scale:Math.abs(values[i]*scale);
    if (Number.isFinite(v)&&v>best) {best=v;pos=i;}
  }
  return pos;
}
class Balance extends CurveView {
  constructor(data) {
    super();
    const f=this.f=data.fields;
    this.data=data;
    this.first=0;
    this.count=data.n;
    this.time=data.type==="series";
    this.profile=data.type==="profile";
    this.polar=data.type==="polar";
    this.jumpSize=this.time?120:5;
    this.zoom=0;
    this.right=false;
    this.delta=false;
    this.expanded=false;
    this.events=[];
    this.tab="forces";
    this.metric="lift_n";
    this.hasJets=f.drive.some(x=>x===1||x===2);
    this.hasPair=f.drive.includes(2);
    this.hasProp=f.drive.includes(0);
    this.pin=data.cursor??0;
    if (this.time) {
      this.breaks=Uint8Array.from(f.segment,(v,i)=>i>0&&v!==f.segment[i-1]);
      this.events=labEvents(f);
      if (this.events.length<=7) this.jumps=this.events;
      if (f.fire.some(v=>v>0)||f.line_lps.some(v=>v>0)) {
        this.tab="engine";
        this.metric=f.combustion?"combustion":"fire";
        const cut=f.valve.findIndex((v,i)=>i>0 && !v && f.valve[i-1]);
        this.pin=cut>=0?cut:biggest(f.fire);
      } else if (this.hasJets) {
        this.tab="engine";
        this.metric="jet1_n";
        this.pin=this.hasPair?extreme(f.my_nm,1,0):biggest(f.jet1_n);
      }
    }
    if (this.profile) {
      this.tab="sensor";
      this.metric="v_ms";
      this.invalid=Uint8Array.from(f.visivel,v=>!v);
    }
    this.idx=this.pin;
    this.window();
  }
  tickLabel(i,digits) {
    if (this.polar) return fmt(this.f.elevation_rad[i]*degrees,1)+"°";
    if (this.profile) return fmt(this.f[this.data.axis][i],3)+" m";
    return super.tickLabel(i,digits);
  }
  groups() {
    if (this.profile) return {sensor:["Sonda",["v_ms","vx_ms","vy_ms","vz_ms","q_local_pa","rho_local_kg_m3"]]};
    const result={
      forces:["Forças",["lift_n","drag_n","side_n","vertical_n","thrust_n","cl","cd","ratio"]],
      moments:["Momentos",["mz_nm","mx_nm","my_nm","cm"]]
    };
    if (this.f.generic.includes(0) && wingKeys.some(k=>this.f[k])) result.wings=["Asas",[
      ...(this.f.hole_d.some(d=>d>0)||this.data.base?.hole_d.some(d=>d>0)?["flow_m3s","dp_pa","hole_d","lost_lift_n","extra_drag_n"]:[]),...wingKeys]];
    if (this.hasJets||this.hasProp) result.engine=["Motor",[
      ...(this.hasJets?Object.keys(quantities).filter(k=>k.startsWith("jet1_")):[]),
      ...(this.hasProp?["rpm","shaft_w","shaft_nm","blades_nm","wake_ms","exhaust_k","line_lps","film_kg","ignition_s","combustion","fire","engine_damage","prop_damage"]:[]),
      "throttle","thrust_n"]];
    result.air=["Ar",["speed","alpha","beta","rho","pressure_pa","temperature_k","gravity","q_pa","mach"]];
    result.control=["Comandos",["flap_rad","aileron","rudder","elevator","throttle"]];
    return result;
  }
  setup() {
    this.tabs=this.groups();
    nav($("channels"),Object.fromEntries(Object.entries(this.tabs).map(([k,v])=>[k,v[0]])),this.tab,id=>{
      this.tab=id;
      this.metric=this.tabs[id][1].find(k=>this.f[k]);
      highlight($("channels"),id);
      this.configure(); this.update();
    });
    if (this.time) this.eventsUI();
    $("reset").textContent=this.time?"Referência":this.profile?"Centro":"Ângulo inicial";
    $("help").textContent=this.time?"Clique ou arraste na série. As setas avançam 1/120 s. Com Shift, avançam um segundo.":
      this.profile?"O eixo horizontal dá a posição da sonda sobre "+this.data.axis[0].toUpperCase()+". O sombreado mostra as posições sem leitura de ar.":
      "O eixo horizontal mostra o ângulo vertical do fluxo. Clique no gráfico ou use ← e →. Com Shift, percorra cinco posições.";
    this.configure();
  }
  configure() {
    const actions=$("actions"), tray=$("option"), lower=$("detail-controls");
    for (const el of [actions,tray,lower]) el.replaceChildren();
    const names=this.tabs[this.tab][1].filter(k=>this.f[k]).map(k=>[k,quantities[k][0]]);
    const selector=dropdown(tray,"Grandeza da balança",Object.fromEntries(names),this.metric,key=>{
      this.metric=key; this.configure(); tray.firstElementChild.focus({preventScroll:true}); this.update();
    });
    selector.title=quantities[this.metric][0];
    const second=this.second();
    if (second&&this.data.base) dropdown(tray,"Lado",{"0":"Esquerda","1":"Direita"},+this.right,v=>{
      this.right=v==="1"; this.update();
    });
    if (this.time) dropdown(lower,"Janela de tempo",{"0":"Série completa","1200":"Janela de 10 s","240":"Janela de 2 s","60":"Janela de 0,5 s"},this.zoom,value=>{
      this.zoom=+value; this.window(); this.update();
    });
    if (this.data.base) {
      const toggle=button(lower,"Atual − base",()=>{this.delta=!this.delta; press(toggle,this.delta); this.update();});
      press(toggle,this.delta);
    }
    const at=choice=>{
      let best=-Infinity, index=-1;
      for (const c of this.curves) {
        const values=this.f[c.key], i=extreme(values,c.scale,choice);
        const score=choice*(values[i]*c.scale+c.offset);
        if (i>=0 && score>best) {best=score;index=i;}
      }
      if (index>=0) this.move(index,true);
    };
    for (const [label,sign] of [["Mínimo",-1],["Máximo",1]]) {
      button(lower,label,()=>at(sign)).title=label+" das curvas visíveis, considerando o ensaio inteiro";
    }
    if (this.polar && extreme(this.f.ratio)>=0) button(actions,"Ir à melhor razão L/D",()=>{
      this.tab="forces";this.metric="ratio";this.delta=false;
      highlight($("channels"),this.tab);
      this.configure();this.move(extreme(this.f.ratio),true);
    });
    if (this.hasPair&&!this.profile) {
      const yaw=this.metric==="my_nm";
      button(actions,yaw?"Ver empuxo dos jatos":"Ver momento de guinada",()=>{
        this.tab=yaw?"engine":"moments"; this.metric=yaw?"jet1_n":"my_nm";
        highlight($("channels"),this.tab);
        this.configure();this.update();
      });
    }
  }
  second() {
    const other=otherSide(this.metric);
    if (other&&this.f[other]&&(this.metric.startsWith("left_")||this.hasPair)) return other;
    return null;
  }
  update() {
    const i=this.idx, f=this.f, data=this.data, metric=this.metric, second=this.second();
    const [name,unit,digits,scale=1,offset=0]=quantities[metric];
    const curve=(key,title,dashed=false)=>({key,title,unit,digits,scale,offset,dashed});
    const k=second&&this.right&&data.base?second:metric;
    this.curves=[curve(k,name)];
    if (data.base) {
      f.old=data.base[k];
      if (this.delta) {
        // A diferença de temperaturas é expressa sem o deslocamento de kelvin.
        if (this.lastDelta!==k) {
          f.delta=Float32Array.from(f[k],(v,j)=>v-f.old[j]);
          this.lastDelta=k;
        }
        this.curves=[{...curve("delta","Atual − base"),offset:0}];
      } else this.curves=[curve(k,"Atual"),curve("old","Base",true)];
    } else if (second) this.curves=[curve(k,"Esquerda"),curve(second,"Direita")];
    const label=this.tickLabel(i,3);
    this.updateStrip(i,label);
    slider(i,this.count-1,this.time?"Tempo":this.profile?"Posição":"Fluxo",label);
    if (this.time) {
      this.updateEvents(i);
      side("Instante","Trecho "+(f.segment[i]+1),fmt(i/120,3),"s");
    } else if (this.polar) {
      side("Fluxo vertical","Ponto "+(i+1)+" de "+this.count,fmt(f.elevation_rad[i]*degrees,1),"°");
    } else {
      side("Sonda · "+data.axis[0].toUpperCase(),"Ponto "+(i+1)+" de "+this.count,fmt(f[data.axis][i],4),"m");
    }
    this.measured=key=>key===k||(!data.base&&key===second);
    if (this.profile) this.probeSummary(i);
    else {
      if (data.base) {
        const value=v=>fmt(v*scale+offset,digits)+" "+unit;
        if (this.delta) {row("Atual",value(f[k][i]),"em");row("Base",value(f.old[i]),"hot");}
        else row("Atual − base",fmt(scale*(f[k][i]-f.old[i]),digits,true)+" "+unit,"em");
      }
      this.summary(i);
      if (this.polar) this.initial(k);
    }
    draw();
  }
  probeSummary(i) {
    const f=this.f;
    row("Posição","XYZ em m");
    for (const k of ["x","y","z"]) row("Eixo "+k.toUpperCase(),fmt(f[k+"_m"][i],4));
    if (f.visivel[i]) {
      if (!this.measured("v_ms")) row("Rapidez",fmt(f.v_ms[i],2)+" m/s");
      if (f.rho_local_kg_m3&&!this.measured("rho_local_kg_m3")) row("Densidade local",fmt(f.rho_local_kg_m3[i],4)+" kg/m³");
      if (!this.measured("q_local_pa")) row("Pressão dinâmica",fmt(f.q_local_pa[i],1)+" Pa");
    } else note("O ponto está dentro do modelo. A sonda não mede o ar nesta posição.",true);
  }
  initial(k) {
    const box=node("details");
    box.append(node("summary","Antes da varredura")); box.open=this.expanded;
    box.ontoggle=()=>{if (box.isConnected) this.expanded=box.open;};
    const [name,unit,digits,scale=1,offset=0]=quantities[this.metric];
    const point=(f,label)=>{
      row("Fluxo · "+label,fmt(f.elevation_rad[0]*degrees,2)+"°","",box);
      row(name,fmt(f[k][0]*scale+offset,digits)+" "+unit,"",box);
    };
    point(this.data.origin,"atual");
    if (this.data.originBase) point(this.data.originBase,"base");
    $("details").append(box);
    if (this.data.originBase&&!this.data.base) note("As duas configurações usam eixos diferentes. A base só está disponível antes da varredura.");
  }
  summary(i) {
    const f=this.f, d=f.drive[i], base=this.data.base, hot=(f.combustion||f.fire)[i]>0;
    const show=(label,key,n,unit,scale=1,offset=0)=>{
      if (!f[key] || this.measured(key)) return;
      const fmtField=data=>fmt(data[key][i]*scale+offset,n);
      const both=base && fmtField(base)!==fmtField(f);
      row(label,fmtField(f)+(both?" / "+fmtField(base):"")+" "+unit);
    };
    if (this.tab==="engine" && d===0) {
      show("Rotação","rpm",0,"rpm"); show("Metal do escape","exhaust_k",1,"°C",1,-273.15);
      row("Válvula",f.valve[i]?"Aberta":"Fechada");
      show("Vazamento","line_lps",2,"mL/s",1000); show("Película","film_kg",3,"g",1000);
      if (f.combustion && !this.measured("combustion")) row("Chama ativa",fmt(f.combustion[i]*100,1)+" %",hot?"hot":"");
      if ((!f.combustion || f.fire[i]>0&&!hot) && !this.measured("fire")) row("Indicador de chama",fmt(f.fire[i]*100,1)+" %");
      if (f.motor_origin_s?.[i]>=0) row("Origem no voo",fmt(f.motor_origin_s[i],3)+" s");
      if (f.motor_faults?.[i]) {
        const names=["Motor","Potência parcial","Bomba","Alternador"];
        note("Falhas do voo · "+names.filter((_,k)=>f.motor_faults[i]&(1<<k)).join(", "),true);
      }
      if (f.interlock?.[i]) note("A proteção da bancada cortou a alimentação.",true);
      if (f.fire[i]>0&&!hot) note("Sem nova queima. O indicador decai enquanto a fumaça se dissipa.");
      else if (hot&&!f.valve[i]) note(f.combustion?"A válvula já está fechada. Ainda há queima do combustível residual.":"A válvula está fechada. O indicador inclui o período de dissipação.");
    } else if ((this.tab==="engine"||this.tab==="moments")&&(d===1||d===2)) {
      show(d===2?"Empuxo esquerdo":"Empuxo","jet1_n",2,"N");
      if (d===2) show("Empuxo direito","jet2_n",2,"N");
      show("Tração axial","thrust_n",2,"N");
      show("Momento de guinada","my_nm",1,"N·m",-1);
      if (d===2) row("Ignição E / D",[f.ignition[i],f.ignition_r[i]].map(x=>x?"Ligada":"Cortada").join(" / "));
      note("O empuxo líquido soma a parcela de pressão ao empuxo bruto e desconta o arrasto de admissão.");
    } else if (this.tab==="air") {
      show("Pressão","pressure_pa",2,"kPa",.001); show("Temperatura","temperature_k",1,"°C",1,-273.15);
      show("Densidade","rho",4,"kg/m³"); show("Velocidade","speed",2,"m/s");
      show("Pressão dinâmica","q_pa",1,"Pa"); show("Gravidade","gravity",2,"m/s²");
    } else if (this.tab==="control") {
      show("Ailerons","aileron",1,"%",100); show("Profundor","elevator",1,"%",100);
      show("Leme","rudder",1,"%",100); show("Flaps","flap_rad",1,"°",degrees);
      show("Sustentação","lift_n",0,"N");
    } else if (this.tab==="wings" && f.generic[i]===0 && (f.hole_d[i]||base?.hole_d[i])) {
      show("Diâmetro","hole_d",1,"cm",100); show("Vazão","flow_m3s",2,"m³/s"); show("Diferença de pressão","dp_pa",0,"Pa");
      show("Rolagem","mz_nm",1,"N·m",-1);
      note("A vazão positiva atravessa a asa para cima. Nas semiasas, as estações vão da raiz à ponta.");
    } else if (this.tab==="moments") {
      show("Rolagem","mz_nm",1,"N·m",-1); show("Arfagem","mx_nm",1,"N·m"); show("Guinada","my_nm",1,"N·m",-1);
      note("Valores positivos indicam asa direita para baixo, nariz para cima e guinada à direita.");
    } else {
      show("Vento","speed",1,"m/s");
      if (f.generic[i]===0 && (f.hole_d[i]||base?.hole_d[i])) show("Furo","hole_d",1,"cm",100);
      else show("Flaps","flap_rad",1,"°",degrees);
      show("Sustentação","lift_n",0,"N"); show("Arrasto","drag_n",0,"N"); show("Razão L/D","ratio",2,"");
      if (!Number.isFinite(f.cl[i])) note("Os coeficientes ficam indefinidos sem pressão dinâmica suficiente.");
    }
    if (base) note("Nos valores em par, a configuração atual vem primeiro e a base em seguida.");
    if (this.time&&this.events.length>2) {
      const event=this.events.findLast(([at])=>at<=i);
      if (event&&i-event[0]<90) note(trimTime(event[0])+" · "+event[2],true);
    }
  }
}
