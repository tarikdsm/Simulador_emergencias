// SPDX-License-Identifier: GPL-3.0-only
const slices={
  ZY:{label:"Perfil ZY",h:2,v:1,d:0,sign:-1},
  XY:{label:"Frente XY",h:0,v:1,d:2,sign:-1},
  XZ:{label:"Planta XZ",h:0,v:2,d:1,sign:1}
};
const metrics={speed:["Velocidade","m/s",2],up:["Vertical","m/s",2],pressure:["Pressão dinâmica","Pa",1],density:["Densidade","kg/m³",4]};
const axis="XYZ";
const swatches=[[31,61,108],[25,121,162],[45,191,179],[195,218,136],[255,184,85],[249,109,72]];
const deviations=[[21,89,139],[59,164,206],[165,217,229],[246,239,209],[254,184,103],[230,105,63],[173,45,53]];
const pairColors=["#040f15","#a276d9","#51c787"];
function ramp(swatches) {
  return Array.from({length:256},(_,index)=>{
    const t=index/255*(swatches.length-1), i=Math.min(Math.floor(t),swatches.length-2);
    return "rgb("+swatches[i].map((a,k)=>Math.round(a+(t-i)*(swatches[i+1][k]-a))).join(",")+")";
  });
}
const palette=ramp(swatches), symmetric=ramp(deviations);
function windFrames(data) {
  const frames=[], n=data.dims.reduce((a,b)=>a*b,1), f=data.fields;
  for (const old of f.ar_inicial?[false,true]:[false]) {
    const mask=old?f.ar_inicial:f.ar, v=old?f.velocidade_inicial_ms:f.velocidade_ms;
    const values={};
    for (const key in metrics) values[key]=new Float32Array(n);
    for (let k=0;k<n;++k) {
      if (!mask[k]) continue;
      const x=v[3*k],y=v[3*k+1],z=v[3*k+2];
      const rho=f.rho_local_kg_m3?f.rho_local_kg_m3[k]:data.density;
      const vv=x*x+y*y+z*z;
      values.speed[k]=Math.sqrt(vv);
      values.up[k]=y;
      values.density[k]=rho>0?rho:NaN;
      values.pressure[k]=.5*values.density[k]*vv;
    }
    frames.push({mask,v,values});
  }
  return frames;
}
function differences(before,after) {
  const n=after.mask.length;
  const mask=new Uint8Array(n), state=new Uint8Array(n), v=new Float32Array(3*n);
  const values={};
  for (const key in metrics) values[key]=new Float32Array(n);
  for (let k=0;k<n;++k) {
    state[k]=before.mask[k]+2*after.mask[k];
    if (state[k]!==3) continue;
    mask[k]=1;
    for (let d=0;d<3;++d) v[3*k+d]=after.v[3*k+d]-before.v[3*k+d];
    for (const name in metrics) values[name][k]=after.values[name][k]-before.values[name][k];
  }
  return {mask,v,state,values};
}
class Wind {
  constructor(data) {
    this.data=data;
    this.f=data.fields;
    this.plane=data.plane;
    this.dims=data.dims;
    this.strides=[1,this.dims[0],this.dims[0]*this.dims[1]];
    this.volume=this.dims.every(n=>n>1);
    this.reference=!!this.f.ar_inicial;
    this.old=false;
    this.metric=sample.startsWith("asa-")||sample==="helice"||sample==="molinete"?"up":"speed";
    this.cursor=this.dims.map(v=>Math.floor(v/2));
    this.vectors=true;
    this.rotated=false;
    this.current=data;
    this.base=data.prior;
    this.actual=windFrames(data);
    this.before=data.prior?windFrames(data.prior):null;
    this.changes=null;
    this.delta=false;
    this.showSeries(!!data.delta);
  }
  showSeries(useDelta) {
    this.delta=useDelta;
    if (useDelta && !this.changes) this.changes=this.actual.map((frame,i)=>differences(this.before[i],frame));
    this.frames=useDelta?this.changes:this.actual;
    this.limits={};
    for (const name in metrics) {
      let lo=Infinity,hi=-Infinity;
      for (const frame of this.frames) {
        const a=frame.values[name];
        for (let k=0;k<a.length;++k) if (frame.mask[k] && Number.isFinite(a[k])) {
          lo=Math.min(lo,a[k]); hi=Math.max(hi,a[k]);
        }
      }
      if (!Number.isFinite(lo)) {lo=0; hi=1;}
      const absolute=Math.max(Math.abs(lo),Math.abs(hi),.01);
      this.limits[name]=name==="up"?[-absolute,absolute]:[lo,hi];
    }
  }
  axes() {
    const s=slices[this.plane];
    return this.rotated?{...s,h:s.v,v:s.h,sign:-s.sign}:s;
  }
  fit() {
    const s=slices[this.plane], size=k=>this.dims[k]*this.data.step[k];
    this.rotated=size(s.h)<.87*size(s.v);
    this.rotateCheckbox.checked=this.rotated;
  }
  setup() {
    const tray=$("option"),actions=$("actions"),control=$("detail-controls");
    const keys={};
    for (const key in metrics) if (key!=="density"||this.f.rho_local_kg_m3||this.data.prior?.fields.rho_local_kg_m3) keys[key]=metrics[key][0];
    nav($("channels"),keys,this.metric,id=>{
      this.metric=id;
      highlight($("channels"),id);
      this.update();
    });
    if (this.volume) dropdown(tray,"Plano de corte",Object.fromEntries(Object.entries(slices).map(([k,v])=>[k,v.label])),
      this.plane,value=>{this.plane=value;this.fit();this.update();});
    else tray.append(node("span",this.axes().label,"muted"));
    if (this.reference) dropdown(tray,"Campo de velocidade",{"projected":"Projetado","initial":"Inicial"},"projected",id=>{
      this.old=id==="initial";
      this.update();
    });
    $("controls").hidden=!this.volume;
    if (!this.volume) button(control,"Centralizar",()=>this.reset());
    $("reset").textContent="Centralizar";
    const label=node("label","Setas no plano"),check=node("input");
    check.type="checkbox";
    check.checked=this.vectors;
    check.onchange=()=>{this.vectors=check.checked;draw();};
    label.prepend(check); control.append(label);
    const spin=node("label","Girar 90°");
    this.rotateCheckbox=node("input");
    this.rotateCheckbox.type="checkbox";
    this.rotateCheckbox.onchange=()=>{ this.rotated=this.rotateCheckbox.checked; this.update(); };
    spin.prepend(this.rotateCheckbox);
    control.append(spin);
    if (this.before) {
      const switcher=button(control,"Atual − base",()=>{
        this.showSeries(!this.delta);
        press(switcher,this.delta);
        this.update();
      });
      press(switcher,this.delta);
      if (this.data.fileName) button(control,"Inverter comparação",()=>{
        [this.actual,this.before]=[this.before,this.actual];
        [this.current,this.base]=[this.base,this.current];
        this.changes=null;
        this.showSeries(true);
        press(switcher,true);
        $("guide").textContent="Atual − base   /   "+this.current.fileName+" − "+this.base.fileName;
        this.update();
      });
    }
    this.fit();
    button(actions,"Mínimo no corte",()=>this.extreme(-1));
    button(actions,"Máximo no corte",()=>this.extreme(1));

  }
  offset(pos) { return pos[0]+pos[1]*this.strides[1]+pos[2]*this.strides[2]; }
  indices(i,j) {
    const s=this.axes(),pos=this.cursor.slice();
    pos[s.h]=i;
    pos[s.v]=s.sign===1?j:this.dims[s.v]-1-j;
    return pos;
  }
  coord(d,pos) {return this.data.origin[d]+this.data.step[d]*pos;}
  reset() {
    this.cursor=this.dims.map(n=>Math.floor(n/2));
    this.update();
  }
  move(index) {
    const d=this.axes().d;
    this.cursor[d]=clamp(index,0,this.dims[d]-1);
    this.update();
  }
  step(d) {this.move(this.cursor[this.axes().d]+d);}
  point(x,y) {
    const r=this.rect;
    const i=clamp(Math.floor((x-r.x)/r.dx),0,r.w-1), j=clamp(Math.floor((y-r.y)/r.dy),0,r.h-1);
    this.cursor=this.indices(i,j);
    this.update();
  }
  key(key,shift) {
    const s=this.axes(),n=shift?5:1;
    const mv={ArrowLeft:[s.h,-n],ArrowRight:[s.h,n],ArrowUp:[s.v,-s.sign*n],ArrowDown:[s.v,s.sign*n],
      q:[s.d,-n],e:[s.d,n]}[key.length===1?key.toLowerCase():key];
    if (!mv) return false;
    const [a,inc]=mv;
    this.cursor[a]=clamp(this.cursor[a]+inc,0,this.dims[a]-1);
    this.update();
    return true;
  }
  extreme(sign) {
    const a=this.frames[+this.old],s=this.axes();
    let best=-Infinity,pos=this.cursor;
    for (let i=0;i<this.dims[s.h];++i) for (let j=0;j<this.dims[s.v];++j) {
      const p=this.indices(i,j), k=this.offset(p);
      if (!a.mask[k]) continue;
      const v=sign*a.values[this.metric][k];
      if (v>best) { best=v; pos=p; }
    }
    if (Number.isFinite(best)) this.cursor=pos;
    this.update();
  }
  update() {
    const s=this.axes(), d=s.d;
    const k=this.offset(this.cursor), field=this.frames[+this.old], ok=field.mask[k];
    $("help").textContent="Clique na seção ou use as setas. "+(this.volume?"Q e E trocam a camada. ":"")+
      (this.delta?"Verde indica ar só no atual. Roxo indica ar só na base. A escala considera a camada visível.":this.volume?
       "A escala de cores é a mesma em todo o volume.":"Este arquivo contém uma única seção.");
    const layer=this.cursor[d]+1+" / "+this.dims[d];
    const [label,unit,digits]=metrics[this.metric];
    if (this.delta) {
      const decimals=unit==="m/s"?3:digits;
      const read=(frame,sign=false)=>frame.mask[k]?fmt(frame.values[this.metric][k],decimals,sign):"—";
      const a=this.before[+this.old],b=this.actual[+this.old];
      const value=ok?read(field,true):["Sem leitura","Só na base","Só no atual"][field.state[k]];
      const labels=[["Base",read(a),unit],["Atual",read(b),unit],["Variação",read(field,true),unit]];
      readings(labels);
      $("readings").style.gridTemplateColumns="repeat(3,minmax(0,1fr))";
      slider(this.cursor[d],this.dims[d]-1,"Camada "+axis[d],layer);
      plot.setAttribute("aria-label",s.label+" · "+layer+" · "+label+" · "+labels.map(r=>r.join(" ")).join(", "));
      side("Δ "+label,this.volume?"Camada "+layer:"Atual − base",value,ok?unit:"");
      for (let j=0;j<3;++j) {
        row(axis[j]+" = "+fmt(this.coord(j,this.cursor[j]),3)+" m",ok?fmt(field.v[3*k+j],3,true)+" m/s":"—",j===d?"em":"");
      }
      note("Base   /   "+(this.base.fileName||this.base.title));
      note("Cada eixo mostra a variação da velocidade naquele ponto. As setas mostram a mudança no plano. A cor de Velocidade compara os módulos.");
      draw();
      return;
    }
    const val=name=>ok?fmt(field.values[name][k],metrics[name][2]):"—";
    const keys=this.metric==="density"?["density","speed","pressure"]:["speed","up","pressure"];
    const labels=keys.map(name=>[metrics[name][0],val(name),metrics[name][1]]);
    readings(labels);
    $("readings").style.gridTemplateColumns="repeat(3,minmax(0,1fr))";
    slider(this.cursor[d],this.dims[d]-1,"Camada "+axis[d],layer);
    plot.setAttribute("aria-label",s.label+" · "+layer+" · "+labels.map(r=>r.join(" ")).join(", "));
    side("Na mira",this.volume?"Camada "+layer:"Corte fixo",ok?val(this.metric):"Sem leitura",ok?metrics[this.metric][1]:"");
    for (let j=0;j<3;++j) {
      const v=field.v[3*k+j];
      row(axis[j]+" = "+fmt(this.coord(j,this.cursor[j]),3)+" m",ok?fmt(v,2,true)+" m/s":"—",j===d?"em":"");
    }
    row("Densidade local",ok&&Number.isFinite(field.values.density[k])?val("density")+" kg/m³":"—");
    if (this.reference && this.frames[0].mask[k] && this.frames[1].mask[k]) {
      const delta=this.frames[0].values.speed[k]-this.frames[1].values.speed[k];
      row("Projeção − inicial",fmt(delta,3,true)+" m/s");
    }
    if (this.current.bore) row("Vazão do volume no furo",fmt(this.current.bore,4)+" m³/s","hot");
    if (this.before) note("Base   /   "+(this.base.fileName||this.base.title));
    if (ok) note("As setas indicam a direção no plano. A velocidade e a pressão dinâmica usam as três componentes do vento.");
    else note("Célula sem amostra de ar. Mova a mira para uma área colorida.");
    draw();
  }
  paint() {
    const s=this.axes(),field=this.frames[+this.old],v=field.v;
    const scaleColors=this.delta||this.metric==="up"?symmetric:palette;
    let [lo,hi]=this.limits[this.metric];
    const w=this.dims[s.h],h=this.dims[s.v];
    const unitX=this.data.step[s.h],unitY=this.data.step[s.v];
    const scale=Math.min((width-72)/(w*unitX),(height-69)/(h*unitY));
    const dx=unitX*scale,dy=unitY*scale;
    const x=(width-w*dx)/2+20,y=(height-h*dy-45)/2;
    this.rect={x,y,dx,dy,w,h};
    const a=field.values[this.metric];
    const idx=(i,j)=>this.strides[s.h]*i+this.strides[s.v]*(s.sign===1?j:h-1-j)+this.strides[s.d]*this.cursor[s.d];
    if (this.delta) {
      let max=.01;
      for (const frame of this.frames) {
        const values=frame.values[this.metric];
        for (let j=0;j<h;++j) for (let i=0;i<w;++i) {
          const k=idx(i,j);
          if (frame.mask[k] && Number.isFinite(values[k])) max=Math.max(max,Math.abs(values[k]));
        }
      }
      lo=-max; hi=max;
    }
    ctx.fillStyle="#040f15"; ctx.fillRect(x,y,w*dx,h*dy);
    ctx.save(); ctx.beginPath(); ctx.rect(x,y,w*dx,h*dy); ctx.clip();
    for (let j=0;j<h;++j) for (let i=0;i<w;++i) {
      const k=idx(i,j);
      if (this.delta && !field.mask[k]) ctx.fillStyle=pairColors[field.state[k]];
      else if (!field.mask[k] || !Number.isFinite(a[k])) continue;
      else ctx.fillStyle=scaleColors[hi>lo?clamp(Math.round(255*(a[k]-lo)/(hi-lo)),0,255):126];
      ctx.fillRect(x+i*dx,y+j*dy,dx+.8,dy+.8);
    }
    if (this.vectors) {
      const aX=Math.max(1,Math.round(36/dx)), aY=Math.max(1,Math.round(32/dy));
      for (let j=Math.floor(aY/2);j<h;j+=aY) for (let i=Math.floor(aX/2);i<w;i+=aX) {
        const k=idx(i,j), u=v[3*k+s.h], t=v[3*k+s.v]*s.sign;
        if (!field.mask[k] || u*u+t*t<.0001) continue;
        ctx.save(); ctx.translate(x+(i+.5)*dx,y+(j+.5)*dy); ctx.rotate(Math.atan2(t,u));
        ctx.beginPath(); ctx.moveTo(-6,0); ctx.lineTo(6,0); ctx.moveTo(2,-3); ctx.lineTo(6,0); ctx.lineTo(2,3);
        ctx.strokeStyle="rgba(3,21,32,.75)"; ctx.lineWidth=2.8; ctx.stroke();
        ctx.strokeStyle="#f3ffff"; ctx.lineWidth=1.15; ctx.stroke();
        ctx.restore();
      }
    }
    ctx.restore();
    ctx.strokeStyle="#55727e"; ctx.lineWidth=1; ctx.strokeRect(x,y,w*dx,h*dy);
    const labels=w*dx>390?4:w*dx>152?2:1;
    for (let i=0;i<=labels;++i) {
      const n=Math.round((w-1)*i/labels);
      const align=labels===1?(i?"left":"right"):i===0?"left":i===labels?"right":"center";
      textAt(x+(n+.5)*dx,y+h*dy+13,fmt(this.coord(s.h,n),2),"#c3d5dc",align);
    }
    for (const j of h*dy>65?[0,(h-1)/2,h-1]:[0,h-1]) {
      const n=s.sign===1?j:h-1-j;
      textAt(x-7,y+(j+.5)*dy,fmt(this.coord(s.v,n),2),"#c3d5dc","right");
    }
    textAt(x-(labels===1?50:7),y+h*dy+13,axis[s.h]+" (m)","#83cdbd","right",11);
    if (h*dy>78) textAt(x-7,y+h*dy*.26,axis[s.v]+" (m)","#83cdbd","right",11);
    else textAt(x-7,y-14,axis[s.v]+" (m)","#83cdbd","right",11);
    const px=x+(this.cursor[s.h]+.5)*dx, py=y+(s.sign===1?this.cursor[s.v]+.5:h-this.cursor[s.v]-.5)*dy;
    for (const [color,n] of [["#001822",4],["#fff4e4",2]]) {
      for (const sign of [1,-1]) {
        line(px+sign*3,py,px+sign*12,py,color,n);
        line(px,py+sign*3,px,py+sign*12,color,n);
      }
    }
    const l=Math.max(62,width*.22),r=width-Math.max(88,width*.22);
    const g=ctx.createLinearGradient(l,0,r,0);
    for (let i=0;i<=12;++i) g.addColorStop(i/12,scaleColors[Math.round(255*i/12)]);
    ctx.fillStyle=hi>lo?g:scaleColors[126]; ctx.fillRect(l,height-17,r-l,8);
    const digs=hi-lo<=.1?3:hi-lo<=10?2:1;
    textAt(l-8,height-13,fmt(lo,digs),"#cadddf","right");
    textAt(r+8,height-13,fmt(hi,digs)+" "+metrics[this.metric][1],"#cadddf","left");
  }
}
