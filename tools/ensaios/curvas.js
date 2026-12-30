// SPDX-License-Identifier: GPL-3.0-only
// Eixo horizontal uniforme. A posição representa um passo, um ângulo ou
// uma posição da sonda. O cursor sempre aponta para uma amostra inteira.
class CurveView {
  tickLabel(i,precision) {return fmt((this.first+i)/120,precision)+" s";}
  jump(i) {this.move(i,true);}
  updateStrip(i,text) {
    const f=this.f;
    const metrics=this.curves.map(c=>[c.title,fmt(f[c.key][i]*c.scale+c.offset,c.digits),c.unit]);
    readings(metrics);
    $("readings").style.gridTemplateColumns="repeat("+metrics.length+",minmax(0,1fr))";
    plot.setAttribute("aria-label",text+" · "+metrics.map(r=>r.join(" ")).join(", "));
  }
  updateEvents(i) {
    $("back").disabled=i===0;
    $("forward").disabled=i===this.count-1;
    const pos=this.events.findIndex(([at])=>at===i);
    $("events").selectedIndex=pos+1;
    for (const btn of $("jumps").children) press(btn,i===+btn.dataset.at);
  }
  window() {
    const span=this.zoom ? Math.min(this.zoom,this.count-1) : this.count-1;
    this.begin=clamp(this.idx-Math.floor(span/2),0,this.count-1-span);
    this.end=this.begin+span;
  }
  move(i,center=false) {
    this.idx=clamp(Math.round(i),0,this.count-1);
    if (center || this.idx<this.begin || this.idx>this.end) this.window();
    this.update();
  }
  reset() {this.move(this.pin,true);}
  step(d) {this.move(this.idx+d);}
  point(x) {
    this.move(this.begin+clamp((x-this.left)/(this.right-this.left),0,1)*(this.end-this.begin));
  }
  key(k,shift) {
    if (k==="ArrowLeft" || k==="ArrowRight") this.step((k==="ArrowLeft"?-1:1)*(shift?(this.jumpSize||120):1));
    else if (k==="Home" || k==="End") this.move(k==="Home"?0:this.count-1);
    else return false;
    return true;
  }
  eventsUI() {
    const list=$("events");
    list.replaceChildren(node("option","Ir para um instante…"));
    for (const [idx,label,full] of this.events) {
      const el=node("option",trimTime(idx+this.first)+"  ·  "+label);
      el.title=full;
      el.value=idx;
      list.append(el);
    }
    list.onchange=()=>{ if (list.selectedIndex) this.jump(+list.value); };
    $("back").onclick=()=>this.jump(this.events.findLast(([i])=>i<this.idx)?.[0]??0);
    $("forward").onclick=()=>this.jump(this.events.find(([i])=>i>this.idx)?.[0]??this.count-1);
    const bar=$("jumps");
    bar.replaceChildren();
    let items=this.jumps;
    if (!items) {
      items=this.events.filter(([i])=>i!==this.count-1).slice(0,4);
      items.push(this.events[this.events.length-1]);
    }
    for (const [i,label] of items) {
      const el=button(bar,label,()=>this.jump(i));
      el.prepend(node("small",trimTime(i+this.first)));
      el.dataset.at=i;
    }
  }
  paint() {
    const top=24, bottom=height-31, left=this.left=width<460?49:62, right=this.right=width-18;
    const span=Math.max(1,this.end-this.begin);
    const x=i=>left+(right-left)*(i-this.begin)/span;
    let min=Infinity,max=-Infinity;
    for (const c of this.curves) {
      const a=this.f[c.key];
      for (let i=this.begin;i<=this.end;++i) {
        const v=a[i]*c.scale+c.offset;
        if (!Number.isFinite(v)) continue;
        min=Math.min(min,v); max=Math.max(max,v);
      }
    }
    if (!Number.isFinite(min)) {textAt(width/2,height/2,"Sem amostras na janela"); return;}
    if (min===max || max-min<.01) { min-=.5; max+=.5; }
    const ideal=(max-min)/(height>=300?5:4);
    const factor=10**Math.floor(Math.log10(ideal));
    const step=[1,2,2.5,5,10].find(s=>s*factor>=ideal)*factor;
    min=Math.floor(min/step)*step;
    max=Math.ceil(max/step)*step;
    if (this.invalid) for (let i=this.begin;i<=this.end;++i) {
      if (!this.invalid[i]) continue;
      const a=Math.max(left,x(i-.5)), b=Math.min(right,x(i+.5));
      ctx.fillStyle="rgba(122,156,172,.18)"; ctx.fillRect(a,top,b-a,bottom-top);
    }
    const y=v=>bottom-(bottom-top)*(v-min)/(max-min);
    for (let n=0;n<=Math.round((max-min)/step);++n) {
      const val=min+n*step, y0=y(val);
      line(left,y0,right,y0,Math.abs(val)<step*.01?"#526c76":"#233b46");
      textAt(left-9,y0,fmt(val,Number.isInteger(step)?0:Math.min(3,Math.max(1,Math.ceil(-Math.log10(step))+(Number.isInteger(step/factor)?0:1)))),"#b0c7cd","right");
    }
    const ticks=Math.min(span,width>670?6:width>455?4:2);
    const precision=span/ticks>120?1:span/ticks>=12?2:3;
    for (let t=0;t<=ticks && this.begin+(span*t/ticks)<=this.end;++t) {
      const i=Math.round(t/ticks*span)+this.begin;
      line(x(i),top,x(i),bottom,"#233b46");
      textAt(x(i),height-13,this.tickLabel(i,precision),"#acc4cc",t===ticks?"right":t?"center":"left");
    }
    const pinShown=this.force && (this.tab==="track" || this.tab==="forces");
    for (const [i] of this.events) {
      if (i<this.begin || i>this.end || (pinShown && Math.abs(x(i)-x(this.pin))<6)) continue;
      line(x(i),top-10,x(i),top-3,"#b5cccf",1.5);
    }
    if (pinShown) {
      const from=x(clamp(this.pin,this.begin,this.end)),to=x(this.idx);
      ctx.fillStyle="rgba(140,221,199,.085)";
      ctx.fillRect(from,top,to-from,bottom-top);
      if (this.pin>=this.begin && this.pin<=this.end) {
        ctx.setLineDash([4,4]); line(from,top,from,bottom,colors[0],1.5); ctx.setLineDash([]);
        textAt(from,top-12,"A",colors[0]);
      }
    }
    for (let k=this.curves.length-1;k>=0;--k) {
      const c=this.curves[k], a=this.f[c.key];
      ctx.beginPath();
      let active=false;
      for (let i=this.begin;i<=this.end;++i) {
        const v=a[i]*c.scale+c.offset;
        if (!Number.isFinite(v)) {active=false;continue;}
        if (active && !this.breaks?.[i]) ctx.lineTo(x(i),y(v));
        else ctx.moveTo(x(i),y(v));
        active=true;
      }
      if (c.dashed) ctx.setLineDash([6,4]);
      ctx.strokeStyle=colors[k]; ctx.lineWidth=k?1.8:2.3; ctx.lineJoin="round"; ctx.stroke();
      if (c.dashed) ctx.setLineDash([]);
    }
    line(x(this.idx),top-7,x(this.idx),bottom+1,"#f7f8f5",1.25);
    this.curves.forEach((c,index)=>{
      const v=this.f[c.key][this.idx]*c.scale+c.offset;
      if (!Number.isFinite(v)) return;
      ctx.beginPath(); ctx.arc(x(this.idx),y(v),4.7,0,2*Math.PI);
      ctx.fillStyle=colors[index]; ctx.fill(); ctx.strokeStyle="#0a1d25"; ctx.lineWidth=1.4; ctx.stroke();
    });
  }
}
