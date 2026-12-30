// SPDX-License-Identifier: GPL-3.0-only
// Aceita somente os esquemas exportados pelo simulador. Os campos textuais
// nunca são interpretados como código ou marcação da página.
function requireValue(value,reason="Arquivo incompleto ou incompatível com a alfa 0.3.") {
  if (!value) throw new Error(reason);
}
function real(text) {
  requireValue(text && text.length<48 && /^[-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?$/i.test(text),"Número inválido no arquivo.");
  const v=Number(text);
  requireValue(Number.isFinite(v)&&Math.abs(v)<1e15,"Número fora da faixa.");
  return v;
}
function csvData(text) {
  const rows=text.replace(/^\uFEFF/,"").trimEnd().split(/\r?\n/);
  requireValue(rows.length>1&&rows.length<=30002,"A série deve ter entre 1 e 30.001 linhas de dados.");
  const keys=rows.shift().split(",");
  requireValue(keys.length<=192 && new Set(keys).size===keys.length,"Confira o cabeçalho do CSV.");
  const columns=Object.fromEntries(keys.map((k,i)=>[k,i]));
  if (keys[0]==="amostra" || keys[0]==="i" || keys[1]==="series_s") return {kind:"bench",data:benchCSV(rows,keys,columns)};
  if (keys[0]==="plano") {
    const delta=Object.hasOwn(columns,"delta_v_ms");
    return {kind:"cut",data:delta?csvDelta(rows,keys,columns):csvCut(rows,keys,columns)};
  }
  const force=Object.hasOwn(columns,"horizontal_ms");
  const required=force?
    ["horizontal_ms","vy_ms","rapidez_ms","trajetoria_rad","carga_continua_y_g","rpm","tanque_l","escape_k","linha_l_s",
     "chama","em_estol","no_solo","acidente","mascara_separacoes","dv_choque_x_ms","dv_choque_y_ms","dv_choque_z_ms",
     ...[...Object.keys(sumTerms),...Object.keys(extraTerms)].map(k=>"dh_"+k+"_ms")]:
    ["cabine_pa","cabine_k","oxigenio_pa","fumaca_mg_m3","radiacao_w_m2","pescoco_fx_n","pescoco_fy_n","pescoco_fz_n",
     "pescoco_momento_nm","estado_id","causa_id","mascara_queimaduras","desmaios",
     ...Object.keys(regions).flatMap(k=>["_x_g","_y_g","_z_g","_k"].map(s=>k+s))];
  requireValue(keys[0]==="tick" && keys[1]==="instante_s" && required.every(k=>Object.hasOwn(columns,k)),
    "Escolha um CSV do piloto, de forças ou da bancada, um corte ou o VTI do volume.");
  const complete=!force&&exposures.every(k=>Object.hasOwn(columns,k));
  if (complete) required.push(...exposures);
  const pulse=complete&&pulseFields.some(k=>Object.hasOwn(columns,k));
  if (pulse) requireValue(pulseFields.every(k=>Object.hasOwn(columns,k)),"O CSV não contém todos os campos do pulso de impacto.");
  let first=0;
  const fields=Object.fromEntries(required.map(k=>[k,new Float32Array(rows.length)]));
  if (pulse) for (const key of pulseFields) fields[key]=new Float32Array(rows.length).fill(NaN);
  for (let i=0;i<rows.length;++i) {
    const row=rows[i].split(",");
    requireValue(row.length===keys.length);
    const tick=real(row[0]);
    if (i===0) first=tick;
    requireValue(Number.isSafeInteger(tick)&&tick>=0&&tick===first+i&&Math.abs(real(row[1])-tick/120)<.00001,
      "Os passos e os tempos do voo precisam ser consecutivos a 120 Hz.");
    for (const key of required) {
      const s=row[columns[key]];
      const initial=force && !i && (key.startsWith("dh_") || key.startsWith("dv_") || key==="mascara_separacoes");
      fields[key][i]=initial&&!s?NaN:real(s);
    }
    if (pulse && pulseFields.some(k=>row[columns[k]])) {
      const part=pulseAreas.indexOf(row[columns.pulso_regiao]), duration=real(row[columns.pulso_janela_ms]);
      const value=real(row[columns.pulso_impacto]), span=Math.round(duration*.12);
      requireValue(part>=0 && value>=0 && duration>=0 && span<=4 && Math.abs(duration*.12-span)<1e-4 &&
        (part?value>0&&span>0:value===0&&span===0),"Região, duração ou valor inválido no pulso de impacto.");
      fields.pulso_regiao[i]=part;
      fields.pulso_impacto[i]=value;
      fields.pulso_janela_ms[i]=duration;
    }
    if (!force) {
      if (complete) requireValue(Number.isInteger(fields.mascara_eventos[i]) && fields.mascara_eventos[i]>=0 && fields.mascara_eventos[i]<1024);
      requireValue(states[fields.estado_id[i]]!==undefined && causes[fields.causa_id[i]]!==undefined &&
        Number.isInteger(fields.mascara_queimaduras[i]) && fields.mascara_queimaduras[i]>=0 && fields.mascara_queimaduras[i]<64);
    }
  }
  return {kind:force?"force":"occupant",first,n:rows.length,fields};
}
function csvCut(rows,keys,cols) {
  requireValue(rows.length===97*49,"Use o CSV da seção completa de 97 × 49 pontos.");
  const plane=rows[0].split(",")[0], s=slices[plane];
  requireValue(Object.hasOwn(slices,plane));
  const dims=[1,1,1], step=[1,1,1], origin=[0,0,0];
  dims[s.h]=97; dims[s.v]=49;
  const n=rows.length, fields={ar:new Uint8Array(n),velocidade_ms:new Float32Array(3*n)};
  const local=Object.hasOwn(cols,"rho_local_kg_m3");
  if (local) fields.rho_local_kg_m3=new Float32Array(n);
  const both=Object.hasOwn(cols,"vx_inicial_ms");
  if (both) {
    fields.ar_inicial=new Uint8Array(n);
    fields.velocidade_inicial_ms=new Float32Array(3*n);
  }
  const result={plane,dims,step,origin,fields};
  const numbers=rows[0].split(",");
  result.density=local && !Object.hasOwn(cols,"rho_kg_m3")?1:real(numbers[cols.rho_kg_m3]);
  result.projected=both;
  if (numbers[cols.vazao_imposta_m3s]) result.bore=real(numbers[cols.vazao_imposta_m3s]);
  const xyz=["x_m","y_m","z_m"];
  const point=(row,pos)=>real(row[cols[xyz[pos]]]);
  step[s.h]=(point(rows[96].split(","),s.h)-point(numbers,s.h))/96;
  step[s.v]=s.sign*(point(rows[97*48].split(","),s.v)-point(numbers,s.v))/48;
  requireValue(step.every(d=>d>0) && result.density>0);
  const base=rows[s.sign===1?0:48*97].split(",");
  for (let i=0;i<3;++i) origin[i]=point(base,i);
  for (let j=0;j<49;++j) for (let i=0;i<97;++i) {
    const row=rows[j*97+i].split(",");
    requireValue(row.length===keys.length && row[0]===plane && real(row[cols.i])===i && real(row[cols.j])===j);
    const pos=[0,0,0];
    pos[s.h]=i; pos[s.v]=s.sign===1?j:48-j;
    const k=pos[0]+dims[0]*(pos[1]+dims[1]*pos[2]);
    for (let d=0;d<3;++d) {
      const expected=origin[d]+pos[d]*step[d];
      requireValue(Math.abs(point(row,d)-expected)<Math.max(1e-6,Math.abs(expected)*5e-7,Math.abs(origin[d])*5e-7),
                   "A seção precisa usar uma grade regular.");
    }
    const active=real(row[cols.visivel]);
    requireValue(active===0||active===1);
    fields.ar[k]=active;
    const old=both&&!!row[cols.vx_inicial_ms];
    if (old) fields.ar_inicial[k]=1;
    if (local&&active) {
      fields.rho_local_kg_m3[k]=real(row[cols.rho_local_kg_m3]);
      requireValue(fields.rho_local_kg_m3[k]>0);
    }
    for (let d=0;d<3;++d) {
      const prefix="v"+"xyz"[d];
      if (active) fields.velocidade_ms[3*k+d]=real(row[cols[prefix+"_ms"]]);
      if (old) fields.velocidade_inicial_ms[3*k+d]=real(row[cols[prefix+"_inicial_ms"]]);
    }
  }
  return result;
}
function csvDelta(rows,keys,cols) {
  requireValue(keys.length===35 && keys[6]==="projetado" && keys[7]==="camada");
  const first=rows[0].split(","), projected=real(first[6]), layer=real(first[7]);
  requireValue((projected===0||projected===1)&&Number.isInteger(layer)&&layer>=1&&layer<=25);
  function subset(which) {
    const columns={...cols,visivel:cols["ar_"+which],rho_local_kg_m3:cols["rho_"+which+"_kg_m3"]};
    for (const d of "xyz") columns["v"+d+"_ms"]=cols["v"+d+"_"+which+"_ms"];
    const cut=csvCut(rows,keys,columns);
    cut.projected=!!projected;
    return cut;
  }
  const now=subset("atual"), base=subset("base");
  const keysDelta=["vx","vy","vz","v","q"];
  for (const entry of rows) {
    const row=entry.split(",");
    requireValue(first[6]===row[6] && first[7]===row[7]);
    const common=row[cols.ar_base]==="1" && row[cols.ar_atual]==="1";
    for (const prefix of keysDelta) {
      const unit=prefix==="q"?"pa":"ms", delta=row[cols["delta_"+prefix+"_"+unit]];
      if (!common) requireValue(delta==="","Há valores de diferença dentro da superfície.");
      else {
        const expected=real(row[cols[prefix+"_atual_"+unit]])-real(row[cols[prefix+"_base_"+unit]]);
        requireValue(Math.abs(expected-real(delta)) < 1e-6*Math.max(1,Math.abs(expected)),
          "A diferença declarada diverge dos dois valores.");
      }
    }
  }
  base.title="Base marcada";
  now.prior=base;
  now.layer=layer;
  now.delta=true;
  return now;
}
function vtiData(text) {
  // Somente ImageData do exportador Godot, com UInt32 e dados little endian.
  // Os blocos binários originais precedem cada vetor com o tamanho em bytes.
  requireValue(text.includes('byte_order="LittleEndian"')&&text.includes('header_type="UInt32"')&&
    text.trimEnd().endsWith("</VTKFile>"),"Use um VTI de Volume 3D exportado pelo jogo.");
  const match=text.match(/<ImageData WholeExtent="([^"]+)" Origin="([^"]+)" Spacing="([^"]+)">/);
  requireValue(match);
  const ext=match[1].trim().split(/\s+/).map(real);
  const origin=match[2].trim().split(/\s+/).map(real), step=match[3].trim().split(/\s+/).map(real);
  requireValue(ext.length===6&&ext[0]===0&&ext[2]===0&&ext[4]===0&&origin.length===3&&step.length===3&&step.every(d=>d>0));
  const dims=[ext[1]+1,ext[3]+1,ext[5]+1];
  const plane=Object.keys(slices).find(key=>{
    const s=slices[key]; return dims[s.h]===97 && dims[s.v]===49 && dims[s.d]===25;
  });
  requireValue(plane,"Esperado um volume de 97 × 49 × 25 pontos.");
  const density=real(text.match(/Name="rho_kg_m3"[^>]*>([^<]+)</)?.[1]?.trim());
  requireValue(density>0);
  const fields={}, n=97*49*25;
  for (const key of ["ar","ar_inicial","velocidade_ms","velocidade_inicial_ms","rho_local_kg_m3"]) {
    const tag='Name="'+key+'"';
    const tagAt=text.indexOf(tag);
    if (key==="rho_local_kg_m3"&&tagAt<0) continue;
    const start=text.indexOf(">",tagAt)+1, end=text.indexOf("</DataArray>",start);
    requireValue(tagAt>=0 && start>tagAt && end>start);
    const buffer=decode(text.slice(start,end)).buffer;
    const mask=key.startsWith("ar");
    const size=n*(mask?1:key.startsWith("vel")?12:4);
    requireValue(buffer.byteLength===size+4 && new DataView(buffer).getUint32(0,true)===size,"Bloco binário inválido no volume.");
    fields[key]=mask?new Uint8Array(buffer,4):new Float32Array(buffer,4);
    requireValue(mask?fields[key].every(x=>x<=1):fields[key].every(x=>Number.isFinite(x)&&Math.abs(x)<1e10));
  }
  for (let i=0;i<n;++i) if (fields.ar[i] && fields.rho_local_kg_m3) requireValue(fields.rho_local_kg_m3[i]>0);
  return {plane,dims,origin,step,density,fields,projected:true};
}
function pair(records) {
  requireValue(records.length===1||records[0].kind!==records[1].kind,"Selecione um CSV de forças e um do piloto, ambos do mesmo voo.");
  const first=Math.max(...records.map(v=>v.first)), last=Math.min(...records.map(v=>v.first+v.n-1));
  requireValue(first<=last,"Os arquivos não têm um intervalo de tempo em comum.");
  const fields={},n=last-first+1;
  for (const rec of records) for (const [key,values] of Object.entries(rec.fields)) {
    fields[key]=values.subarray(first-rec.first,last-rec.first+1);
  }
  return {fields,first,n};
}
function pairCuts(items,files) {
  const [first,second]=items;
  const a=first.data,b=second.data;
  requireValue(!a.prior&&!b.prior,"Cada CSV de diferença já inclui sua própria base.");
  const same=(u,v)=>u.every((x,i)=>Math.abs(x-v[i])<=1e-7*Math.max(1,Math.abs(x),Math.abs(v[i])));
  requireValue(a.plane===b.plane&&same(a.dims,b.dims)&&same(a.step,b.step)&&same(a.origin,b.origin),
    "Use dois arquivos do mesmo plano, com origem, grade e extensão iguais.");
  requireValue(a.projected===b.projected && !!a.fields.ar_inicial===!!b.fields.ar_inicial,
    "Os dois campos devem estar na mesma etapa de cálculo.");
  a.fileName=files[0].name;
  b.fileName=files[1].name;
  a.prior=b;
  a.delta=true;
  return a;
}
async function loadFiles() {
  const files=[...$("files").files];
  if (!files.length) return;
  $("files").value="";
  $("open").disabled=true;
  $("notice").hidden=false;
  $("notice").textContent="Conferindo as amostras…";
  try {
    requireValue(files.length<=2,"Escolha até dois arquivos do mesmo voo ou duas medições de vento na mesma grade.");
    requireValue(files.every(file=>file.size<=80*1024*1024),"O painel aceita até 80 MB por arquivo.");
    const items=await Promise.all(files.map(async file=>/\.vti$/i.test(file.name)?
      {kind:"cut",data:vtiData(await file.text())}:csvData(await file.text())));
    if (items.some(item=>item.kind==="bench")) {
      requireValue(items.length===1,"Abra uma única análise, série ou sonda por vez. A análise já pode incluir a base.");
      const data=items[0].data;
      data.title=({series:"Série da bancada",polar:"Curva da bancada",profile:"Perfil da sonda"})[data.type];
      data.guide=files[0].name;
      source.bench.local=data;
      show("bench","local");
      return;
    }
    const cut=items[0].kind==="cut";
    requireValue(items.every(item=>(item.kind==="cut")===cut),"Separe os arquivos de voo dos ensaios de vento.");
    const data=cut?(items.length===2?pairCuts(items,files):items[0].data):pair(items);
    const volume=cut && data.dims.every(n=>n>1);
    const title=cut?(data.prior?"Comparação local":volume?"Volume local":"Corte local"):files.length>1?"Voo e piloto":items[0].kind==="force"?"Forças do voo":"Sensores do piloto";
    data.title=title;
    if (cut) {
      data.guide=files.length===2?"Atual − base   /   "+files[0].name+" − "+files[1].name:files[0].name;
      if (data.layer) data.guide+="   ·   Camada "+data.layer+"   ·   "+(data.projected?"Volume 3D":"Campo inicial");
    } else data.guide=files.map(file=>file.name).join("  ·  ")+(files.length>1?"  ·  Somente o intervalo em comum. Confira se os dois arquivos são do mesmo voo.":"");
    const area=cut?"cuts":"flights";
    source[area].local=data;
    show(area,"local");
  } catch (err) {
    $("notice").hidden=false;
    $("notice").textContent=err instanceof Error?err.message:"Não foi possível ler o arquivo.";
  } finally { $("open").disabled=false; }
}
