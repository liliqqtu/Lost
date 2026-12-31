"use strict";

// Draft merges only preview changes. Only an explicit Save publishes them.
const mapEditor = (() => {
  const root = $("#editor"), canvas = $("#map"), panel = $("#panel");
  const teams = {player:"我军", enemy:"敌军", ally:"友军"};
  const colors = {player:"#225db2", enemy:"#b33b37", ally:"#20785a"};
  let source, draft, image, pack, chapter, mode, brush, selected, placing, marking;
  let route, showRoute=false;
  let history, future, saved, committed, stroke, hover, eventFocus;
  let size, autoFit, grid=true, pieces=true, preview, turn, locked=false, filter;
  const keyOf = cell => cell.join(",");
  const same = (a,b) => a && b && keyOf(a) === keyOf(b);
  const person = id => draft.units.find(u => u.id === id);
  const actor = u => source.characters[u.character];
  const unitName = id => person(id) ? actor(person(id)).name : id;
  const at = ([x,y]) => draft.units.find(u => same(u.cell,[x,y]));
  const tileAt = ([x,y]) => source.tiles[draft.rows[y][x]];
  const allowed = (cell,flier=false) => tileAt(cell).ground || (flier && tileAt(cell).air);
  const width = () => draft.rows[0].length, height = () => draft.rows.length;
  const dirty = () => committed !== saved;
  const reinforcement = u => source.events.find(e => e.actions.some(a => a.type==="reinforce" && a.unit===u.id));
  const delay = u => draft.turns[reinforcement(u)?.id];
  function notify(message="") {
    const box = $("#notice");
    box.hidden = !message;
    box.replaceChildren(button("关闭",()=>notify()), message);
  }
  function button(text, click, style) {
    const b=element("button", text, style);
    b.onclick=click;
    return b;
  }
  function line(...items) {
    const row=element("div","","line");
    row.append(...items);
    return row;
  }
  function choice(options,value,change,label) {
    const select=element("select","");
    select.setAttribute("aria-label",label);
    for (const [key,title] of Object.entries(options)) select.add(new Option(title,key));
    select.value=value;
    select.onchange=()=>change(select.value);
    return select;
  }
  function number(value,max,label,change) {
    const input=element("input","");
    input.type="number";input.min=1;input.max=max;input.value=value;
    input.setAttribute("aria-label",label);
    input.onchange=()=>{
      if (!input.value || !input.checkValidity()) {
        toast("请输入 1 到 "+max+" 的整数");input.value=value;return;
      }
      change(+input.value);
    };
    return input;
  }
  function busy(message) {
    locked=!!message;
    root.classList.toggle("busy",locked);
    $(".editBody").inert=locked;
    $(".editHead").inert=locked;
    $("#saveState").textContent=message || (dirty()?"● 未保存":"已同步");
  }
  function discard() {
    return !draft || !dirty() || confirm("放弃当前章节尚未保存的更改？");
  }
  async function open(id, merge=false) {
    if (locked || stroke || (!merge && !discard())) { $("#chapter").value=chapter; return; }
    const target=merge ? pack : current;
    root.hidden=false;
    document.body.classList.add("editing");
    notify();busy(merge ? "合并并校验草稿…" : "读取并校验战役…");
    try {
      const request={folder:target.folder,chapter:id};
      const data=merge ? await api("merge_map",{...request,base:saved,patch:committed,
        campaign:source.campaign,board:source.board.id,tileset:source.board.tileset}) : await api("map",request);
      let atlas=null;
      if (data.png) {
        atlas=new Image();
        atlas.src="data:image/png;base64,"+data.png;
        try { await atlas.decode(); } catch { atlas=null; }
      }
      pack=target;source=data;chapter=id;image=atlas;
      draft={rows:data.board.rows, units:data.chapter.units, objective:data.chapter.objectives,
        turns:Object.fromEntries(data.events.filter(e=>e.trigger.type==="turn_start").map(e=>[e.id,e.trigger.turn]))};
      saved=committed=JSON.stringify(draft);
      history=[];future=[];turn=1;preview=false;autoFit=true;
      if (merge) {
        draft=data.merged;
        committed=JSON.stringify(draft);
        // Older undo states predate the external edits and could overwrite them.
        if (dirty()) history.push(saved);
        toast(dirty() ? "已合并到草稿，尚未写入。请核对后保存。撤销可查看磁盘版本。" : "两边修改一致，已同步。");
      }
      mode="paint";filter="used";brush=draft.rows[0][0];showRoute=false;
      selected=placing=marking=eventFocus=stroke=hover=null;
      $("#campaignName").textContent=pack.name;
      $("#chapter").replaceChildren(...pack.chapters.map(c=>new Option(c.id===id ? data.chapter.name : c.name,c.id)));
      $("#chapter").value=id;
      fit();refreshUI();
    } catch(e) {
      if (!draft) {
        root.hidden=true;document.body.classList.remove("editing");
        $("pre").textContent="无法打开地图\n"+e.message;$("#logs").showModal();
      } else {
        $("#chapter").value=chapter;
        if (merge) offerMerge("未合并，原草稿和磁盘文件均保留。\n"+e.message);
        else notify(e.message);
      }
    } finally {busy("");}
  }
  function offerMerge(message) {
    notify(message+"\n合并成功后，撤销历史将从最新磁盘版本开始。");
    $("#notice").append(element("br",""),button("合并到草稿",()=>open(chapter,true),"primary"));
  }
  async function save() {
    if (locked || !dirty()) return;
    if (source.shared.length && JSON.stringify(draft.rows)!==JSON.stringify(JSON.parse(saved).rows) &&
        !confirm("地形也会影响 "+source.shared.join("、")+"，确认保存共用地图？")) return;
    notify();busy("校验并保存…");
    try {
      const result=await api("save_map",{folder:pack.folder,chapter,revision:source.revision,patch:committed});
      saved=committed;source.revision=result.revision;
      toast(result.changed.length ? "已保存，整部战役校验通过" : "文件已是最新版本");
    } catch(e) {
      if(e.code==="stale_map") offerMerge("其他窗口或 AI 已修改战役。可以先合并，再检查并保存。");
      else notify("保存失败\n"+e.message);
    }
    finally {busy("");refreshUI();}
  }
  function remember() {
    const now=JSON.stringify(draft);
    if (now!==committed) {
      history.push(committed);if(history.length>40)history.shift();
      future=[];committed=now;
    }
    refreshUI(true);
  }
  function restore(from,to) {
    if (!from.length || locked || stroke) return;
    to.push(committed);committed=from.pop();draft=JSON.parse(committed);
    placing=marking=selected=hover=null;preview=false;
    fit();
    refreshUI(true);
  }
  function setMode(next) {
    mode=next;preview=false;marking=placing=selected=eventFocus=null;
    if(next==="deploy")pieces=true;
    refreshUI();
  }
  function fit() {
    if (!draft || root.hidden) return;
    const area=$("#viewport");
    size=Math.min(80,Math.max(12,Math.floor(Math.min((area.clientWidth-38)/width(),(area.clientHeight-38)/height()))));
    autoFit=true;draw();
  }
  function paintTile(ctx,id,x,y,s) {
    const t=source.tiles[id];
    if (image && t.x*16<image.width && t.y*16<image.height)
      ctx.drawImage(image,t.x*16,t.y*16,16,16,x,y,s,s);
    else {
      ctx.fillStyle=({森林:"#35674e",道路:"#ac9066",平原:"#90ac73",地板:"#9199a4"})[t.name] ||
        (t.ground?"#b29067":t.air?"#477ca3":"#565b69");
      ctx.fillRect(x,y,s,s);
      ctx.fillStyle="#fff";ctx.font=Math.floor(s*.31)+"px sans-serif";
      ctx.textAlign="center";ctx.textBaseline="middle";ctx.fillText(t.name[0],x+s/2,y+s/2);
    }
  }
  function sample(id,n) {
    const c=element("canvas","");c.width=c.height=n;
    const ctx=c.getContext("2d");ctx.imageSmoothingEnabled=false;
    paintTile(ctx,id,0,0,n);return c;
  }
  function drawRoute(ctx,s) {
    if (!showRoute || !route || stroke) return;
    ctx.save();
    if(route.kind==="blocked") {
      ctx.fillStyle="rgba(0,175,141,.4)";
      for(const [x,y] of route.region)ctx.fillRect(x*s,y*s,s,s);
    } else if(route.kind==="route") {
      ctx.lineJoin=ctx.lineCap="round";
      ctx.beginPath();
      for(const [x,y] of route.path)ctx.lineTo((x+.5)*s,(y+.5)*s);
      ctx.strokeStyle="#102538";ctx.lineWidth=Math.max(4,s*.2);ctx.stroke();
      ctx.strokeStyle="#61ffdc";ctx.lineWidth=Math.max(2,s*.1);ctx.stroke();
    }
    ctx.restore();
  }
  function draw() {
    if(!draft || !size || root.hidden)return;
    const s=size, w=width()*s,h=height()*s;
    if(canvas.width!==w)canvas.width=w;
    if(canvas.height!==h)canvas.height=h;
    const ctx=canvas.getContext("2d");
    ctx.clearRect(0,0,w,h);
    ctx.imageSmoothingEnabled=false;
    const outline=([x,y],color,weight=2)=>{
      ctx.strokeStyle=color;ctx.lineWidth=weight;
      ctx.strokeRect(x*s+weight/2,y*s+weight/2,s-weight,s-weight);
    };
    draft.rows.forEach((row,y)=>row.forEach((id,x)=>paintTile(ctx,id,x*s,y*s,s)));
    if(grid){
      ctx.fillStyle="rgba(13,25,43,.32)";
      for(let x=1;x<width();x++)ctx.fillRect(x*s,0,1,h);
      for(let y=1;y<height();y++)ctx.fillRect(0,y*s,w,1);
    }
    drawRoute(ctx,s);
    if(draft.objective.cell) {
      outline(draft.objective.cell,"#ffd45c",3);
      const [x,y]=draft.objective.cell;
      ctx.fillStyle="#ffd45c";ctx.fillRect(x*s,y*s,s*.3,s*.3);
    }
    const focus=source.events.find(e=>e.id===eventFocus);
    for(const u of draft.units) {
      const when=delay(u);
      if(!pieces || (preview && u.hidden && (!when || when>turn))) continue;
      const [x,y]=u.cell;
      const flagged=focus && (focus.actions.some(a=>a.unit===u.id) || focus.trigger.actor===u.id || focus.trigger.target===u.id);
      const conditional=u.requires_recruited || (u.hidden && (!when || reinforcement(u)?.conditions.length));
      ctx.save();ctx.translate((x+.5)*s,(y+.5)*s);
      ctx.beginPath();
      if(u.team==="enemy")ctx.roundRect(-s*.33,-s*.33,s*.66,s*.66,s*.11);
      else ctx.arc(0,0,s*.36,0,Math.PI*2);
      ctx.fillStyle=colors[u.team];ctx.shadowColor="#0a1019";ctx.shadowBlur=4;ctx.shadowOffsetY=2;
      ctx.fill();ctx.shadowBlur=ctx.shadowOffsetY=0;
      ctx.lineWidth=Math.max(1,s*.045);ctx.strokeStyle="#fff7df";
      if(u.hidden && !preview)ctx.setLineDash([3,2]);
      ctx.stroke();ctx.setLineDash([]);
      ctx.textAlign="center";ctx.textBaseline="middle";ctx.fillStyle="white";
      ctx.font="bold "+Math.floor(s*.39)+"px sans-serif";
      ctx.fillText(actor(u).name[0],0,1);
      if((u.hidden || conditional) && s>=24) {
        const badge=conditional?"?": "T"+when;
        ctx.font="bold "+Math.max(9,Math.floor(s*.23))+"px monospace";
        const bw=Math.min(s,ctx.measureText(badge).width+6);
        ctx.fillStyle="#142638";ctx.fillRect(s*.5-bw,-s*.5,bw,s*.31);
        ctx.fillStyle="#ffdc8d";ctx.fillText(badge,(s-bw)/2,-s*.34,bw);
      }
      ctx.restore();
      if(flagged || u.id===selected || (preview && when===turn))outline(u.cell,"#ffe98d",3);
      if(!allowed(u.cell,actor(u).flies))outline(u.cell,"#ff3947",3);
    }
    if(hover && !preview)outline(hover,"#fff",2);
    $("#fit").textContent=s+" px";
  }

  function terrainPanel() {
    const t=source.tiles[brush], info=element("div","","tileInfo");
    const label=element("div",t.name+" · "+(t.ground?"可部署":t.air?"仅飞行":"禁止部署"));
    label.append(element("small",brush));
    info.append(sample(brush,56),label);
    panel.append(info);
    const cols=number(width(),100,"地图宽度",()=>{}), rows=number(height(),100,"地图高度",()=>{});
    const resize=button("调整尺寸",()=>{
      const w=+cols.value,h=+rows.value;
      if(!w || !h || !cols.checkValidity() || !rows.checkValidity())return;
      const outside=([x,y])=>x>=w || y>=h;
      if(draft.units.some(u=>outside(u.cell)) || (draft.objective.cell && outside(draft.objective.cell)))
        return notify("裁剪区域中存在单位或占领点，请先移动它们。");
      if((w<width() || h<height()) && !confirm("将从右侧或下方裁去多余图块，可以撤销。继续吗？"))return;
      draft.rows=Array.from({length:h},(_,y)=>Array.from({length:w},(_,x)=>draft.rows[y]?.[x] ?? brush));
      hover=null;notify();fit();remember();
    });
    panel.append(line(cols,"×",rows,resize),element("p","向右、向下扩展，用当前图块填充新格。"));
    if(!image)panel.append(authoringOnly ? element("p","独立创作版以色块表示地形。") :
      element("p","无法读取原图集，当前用色块表示地形。","warn"));
    if(source.shared.length)panel.append(element("p","共用地图 · "+source.shared.join("、")+" 的地形会同步改变。","warn"));
    const kinds={used:"本图使用",all:"全部图块"};
    for(const {name} of Object.values(source.tiles))kinds[name]=name;
    const picker=choice(kinds,filter,v=>{filter=v;refreshUI();},"筛选地形");
    picker.id="filter";
    const used=new Set(draft.rows.flat());
    const tiles=Object.keys(source.tiles).filter(id=>filter==="all" || (filter==="used"?used.has(id):source.tiles[id].name===filter));
    const group=element("div","","swatches");
    for(const id of tiles) {
      const tile=source.tiles[id];
      const b=button("",()=>{brush=id;refreshUI(true);},id===brush?"chosen":"");
      b.title=tile.name+" · "+id;
      b.dataset.id=id;
      b.append(sample(id,38),tile.name);
      group.append(b);
    }
    panel.append(line(picker,element("small",tiles.length+" 种")),group);
    panel.append(element("p","左键拖动连续绘制，右键吸取图块。一次笔画可整体撤销。"));
  }
  function deployPanel() {
    const counts=Object.entries(teams).map(([key,name])=>element("strong",name+" "+draft.units.filter(u=>u.team===key).length,"team-"+key));
    panel.append(line(...counts),element("p","拖动单位，或选中后点击空格部署。T 表示增援回合，? 表示有出场条件。"));
    const cur=person(selected);
    if(cur){
      const box=element("div","","box");
      box.append(element("b",actor(cur).name+" · "+actor(cur).role),element("small",cur.id));
      if(cur.hidden || cur.requires_recruited)box.append(element("p","此单位关联出场条件，可调整位置。"));
      else box.append(button("移除部署",()=>{
        if(!confirm("从本章移除 "+actor(cur).name+"？保存时会检查事件和对白引用。"))return;
        draft.units=draft.units.filter(u=>u!==cur);selected=null;remember();
      },"wide danger"));
      panel.append(box);
    }
    const add=element("div","","box");
    const names=Object.fromEntries(Object.entries(source.characters).map(([id,c])=>[id,c.name+" · "+c.role+" ("+id+")"]));
    const who=choice(names,placing?.character || Object.keys(names)[0],()=>{},"角色模板");
    const side=choice(teams,placing?.team || "enemy",()=>{},"部署阵营");
    const place=button(placing?"取消放置":"＋ 添加首发单位",()=>{
      placing=placing?null:{character:who.value,team:side.value};
      selected=null;refreshUI(true);
    },"wide");
    who.disabled=side.disabled=!!placing;
    add.append(who,side,place);panel.append(add);
    panel.append(element("h3","出场名单"));
    for(const u of draft.units) {
      const b=button("",()=>{selected=selected===u.id?null:u.id;placing=null;center(u.cell);refreshUI(true);},
        "person"+(selected===u.id?" chosen":""));
      b.dataset.unit=u.id;
      const flag=u.hidden?" · 增援 "+(delay(u) || "条件"):u.requires_recruited?" · 已招募":"";
      b.append(line(element("strong",actor(u).name+" · "+teams[u.team]+flag,"team-"+u.team),element("small",keyOf(u.cell))),element("small",u.id));
      panel.append(b);
    }
  }
  function actionText(a) {
    switch(a.type) {
      case "reinforce":return "增援 · "+unitName(a.unit)+(person(a.unit)?"  ["+keyOf(person(a.unit).cell)+"]":"");
      case "recruit":return "招募 · "+unitName(a.unit);
      case "give_item":return unitName(a.unit)+" 获得 "+a.item;
      case "set_flag":return "设置 "+a.flag+" = "+a.value;
      case "dialogue":return "对白 · "+a.dialogue;
      default:return a.type;
    }
  }
  function locateEventUnit(unit,event=null) {
    pieces=true;marking=false;eventFocus=event;selected=event ? null : unit.id;
    const marker=$("#goalMarker");
    if(marker){
      marker.classList.remove("chosen");
      marker.textContent="移动占领点 · "+keyOf(draft.objective.cell);
    }
    for (const b of panel.querySelectorAll(".dialogue button"))
      b.setAttribute("aria-pressed",b.dataset.speaker===selected);
    $("#hint").textContent=(event?"事件 · "+event:"说话人")+" · "+actor(unit).name+" ["+keyOf(unit.cell)+"] · "+unit.id;
    center(unit.cell);refreshMap();
  }
  // Load one referenced dialogue on demand. A chapter can contain many long
  // scripts, and the map editor only needs the script currently being read.
  function dialogueBlock(id,label="对白") {
    const details=element("details","","dialogue");
    const body=element("div","");
    details.append(element("summary",label+" · "+id),body);
    let loaded=false;
    details.ontoggle=async()=>{
      if (!details.open || loaded) return;
      loaded=true;
      body.textContent="读取对白…";
      try {
        const data=await api("read_dialogue",{folder:pack.folder,chapter,revision:source.revision,dialogue:id});
        if (!details.isConnected) return;
        body.replaceChildren(element("small",data.file+" · "+data.lines.length+" 句"));
        for (const {speaker,text} of data.lines) {
          const unit=speaker==="narrator" ? null : person(speaker);
          if (unit) {
            const name=actor(unit).name+" ["+keyOf(unit.cell)+"]";
            const locateSpeaker=button(name,()=>locateEventUnit(unit),"team-"+unit.team);
            locateSpeaker.dataset.speaker=speaker;
            locateSpeaker.title="定位 "+speaker+" 的部署格";
            locateSpeaker.setAttribute("aria-pressed",selected===speaker);
            body.append(locateSpeaker);
          } else body.append(element("small",speaker==="narrator" ? "旁白" : speaker+" · 已移出草稿"));
          body.append(element("p",text));
        }
      } catch(e) {
        loaded=false;
        body.textContent=e.message+" 收起再展开可重试。";
      }
    };
    return details;
  }
  function eventsPanel() {
    const goal=draft.objective;
    panel.append(element("h3","胜利条件"));
    const select=choice(goals,goal.victory,v=>{
      draft.objective={victory:v,defeat:"loss_all_players"};
      marking=v==="seize";
      if(v==="seize"){
        const target=draft.units.find(u=>u.team==="enemy" && !u.hidden && allowed(u.cell)) ||
          draft.units.find(u=>allowed(u.cell));
        draft.objective.cell=target?[...target.cell]:[0,0];
      }
      if(v==="survive")draft.objective.rounds=3;
      remember();
    },"胜利条件");
    panel.append(line(select,element("small","全军覆没则失败")));
    if(goal.victory==="seize"){
      const marker=button((marking?"点地图更改":"移动占领点")+" · "+keyOf(goal.cell),()=>{
        marking=!marking;refreshUI(true);
      },"wide"+(marking?" chosen":""));
      marker.id="goalMarker";panel.append(marker);
    }
    if(goal.victory==="survive")panel.append(line("坚守回合",number(goal.rounds,99,"坚守回合",v=>{goal.rounds=v;remember();})));
    if(source.chapter.opening_dialogue)panel.append(dialogueBlock(source.chapter.opening_dialogue,"开场对白"));
    panel.append(element("h3","章节事件 · "+source.events.length));
    if(!source.events.length)panel.append(element("p","本章尚未配置事件。"));
    for(const e of source.events){
      const card=element("div","","box");const t=e.trigger;
      card.append(element("small",e.id));
      if(t.type==="turn_start") {
        card.append(line("玩家回合开始",number(draft.turns[e.id],9999,"触发回合 "+e.id,v=>{draft.turns[e.id]=v;remember();})));
        if(goal.rounds && draft.turns[e.id]>goal.rounds)card.append(element("p","该事件晚于坚守目标。","warn"));
      } else card.append(element("p",unitName(t.actor)+" → "+unitName(t.target)+" · 对话"));
      for(const c of e.conditions)card.append(element("small","条件 · "+(c.type==="unit_alive"?unitName(c.unit)+" 存活":c.flag+" = "+c.value)));
      for(const a of e.actions)card.append(a.type==="dialogue" ? dialogueBlock(a.dialogue) : element("div",actionText(a)));
      const unit=e.actions.find(a=>a.type==="reinforce");
      if(unit || t.actor)card.append(button("在地图上定位",()=>{
        const u=person(unit?.unit || t.actor);
        if(!u)return;
        locateEventUnit(u,e.id);
      },"wide"));
      if(unit)card.append(button("调整增援位置",()=>{
        setMode("deploy");selected=unit.unit;center(person(unit.unit).cell);refreshUI();
      },"wide"));
      panel.append(card);
    }
    if(source.chapter.ending_dialogue)panel.append(dialogueBlock(source.chapter.ending_dialogue,"结束对白"));
  }
  function previewPanel(){
    panel.append(element("h3","第 "+turn+" 回合 · 计划预览"),
      element("p","显示初始站位和截至本回合的计划增援。条件出场以 ? 标记。不会推演战斗、移动或剧情分支。"));
    const goal=draft.objective;
    panel.append(element("b",goals[goal.victory]+(goal.rounds?" "+goal.rounds+" 回合":goal.cell?" ["+keyOf(goal.cell)+"]":"")));
    for(const e of [...source.events].sort((a,b)=>(draft.turns[a.id]||Infinity)-(draft.turns[b.id]||Infinity))) {
      const n=draft.turns[e.id];
      const b=button("",()=>{
        if(n)setTurn(n);
        eventFocus=e.id;draw();
      },"event"+(n===turn?" chosen":""));
      b.append(element("strong",n?"第 "+n+" 回合"+(e.conditions.length?" · 有条件":""):"对话触发"),element("small",e.id));
      for(const a of e.actions)b.append(element("div",actionText(a)));
      panel.append(b);
    }
    panel.append(button("返回编辑",()=>{preview=false;eventFocus=null;refreshUI();},"wide"));
  }
  function routePanel() {
    const box=element("section","","routeInfo");
    const summary=element("strong","");
    const detail=element("p","");
    box.append(summary,detail);
    if(route.kind==="empty") {
      summary.textContent="暂无我军首发单位";
      detail.textContent="添加我军部署后可检查占领路线。";
    } else {
      const blocked=route.kind==="blocked";
      const method=route.flying?"飞行":"地面";
      summary.textContent=blocked ? "首发我军与占领点不连通" :
        (route.conditional?"仅条件出场可达 · ":"")+actor(route.unit).name+" · "+method+" "+(route.path.length-1)+" 格";
      if(blocked || route.conditional)box.classList.add("caution");
      detail.textContent=(blocked ? "绿色标出占领点一侧的"+method+"连通区域。可尝试打通缺口。":
        "按相邻格数画出一条路线。")+"仅检查地形，不计移动消耗、单位阻挡和事件。";
      const toggle=button("",()=>{
        showRoute=!showRoute;
        update();draw();
      },"wide");
      function update(){
        toggle.textContent=(showRoute?"隐藏":"显示")+(blocked?"连通区域":"占领路线");
        toggle.setAttribute("aria-pressed",showRoute);
        detail.hidden=!showRoute;
      }
      toggle.id="routeToggle";
      update();box.append(toggle);
    }
    panel.prepend(box);
  }
  function refreshUI(keep=false) {
    $("#boardName").textContent=source.board.name+"  ·  "+width()+" × "+height();
    const old=panel.scrollTop;
    panel.replaceChildren();
    if(preview)previewPanel();
    else if(mode==="paint")terrainPanel();
    else if(mode==="deploy")deployPanel();
    else eventsPanel();
    route=analyzeSeizeTerrain(draft,source);
    if(route)routePanel();
    else showRoute=false;
    const bad=draft.units.filter(u=>!allowed(u.cell,actor(u).flies));
    if(bad.length)panel.prepend(element("p","无法部署在此地形 · "+bad.map(u=>actor(u).name+" ["+keyOf(u.cell)+"]").join("、"),"warn"));
    if(draft.objective.cell && !allowed(draft.objective.cell))panel.prepend(element("p","占领点需要可步行地形。","warn"));
    panel.scrollTop=keep?old:0;
    for(const b of document.querySelectorAll("[data-mode]"))b.setAttribute("aria-pressed",!preview && mode===b.dataset.mode);
    $("#preview").setAttribute("aria-pressed",preview);
    $("#preview").textContent=preview?"结束预览":"▷　回合预览";
    $("#timeline").max=Math.max(5,draft.objective.rounds||1,...Object.values(draft.turns),turn);
    $("#turn").value=$("#timeline").value=turn;
    $("#schedule").textContent=preview?"计划增援 "+draft.units.filter(u=>u.hidden && delay(u)<=turn).length+" 人":"拖动查看增援";
    $("#undo").disabled=!history.length;$("#redo").disabled=!future.length;
    $("#save").disabled=!dirty();
    if(!locked)busy("");
    $("#saveState").classList.toggle("dirty",dirty());
    $("#hint").textContent=preview?"计划预览 · 仅查看":marking?"点击格子设置占领点":placing?"点空格部署 "+source.characters[placing.character].name:
      mode==="paint"?"拖动绘制 · 右键吸取":mode==="events"?"选择事件，定位出场单位":selected?"点空格移动 "+unitName(selected):"拖动单位或点选部署";
    refreshMap();
  }
  function refreshMap(){
    $("#grid").setAttribute("aria-pressed",grid);
    $("#pieces").setAttribute("aria-pressed",pieces);
    readout();draw();
  }

  function center([x,y]){
    $(".editBody").scrollTop=0;
    const area=$("#viewport");
    area.scrollTo({left:(x+.5)*size-area.clientWidth/2,top:(y+.5)*size-area.clientHeight/2});
  }
  function setTurn(n) {
    turn=Math.min(9999,Math.max(1,Math.round(n)||1));preview=true;
    pieces=true;eventFocus=marking=selected=placing=null;refreshUI();
  }
  function readout(){
    if(!hover) {$("#position").textContent=width()+" × "+height()+" 格";return;}
    const u=at(hover);
    $("#position").textContent="["+keyOf(hover)+"]  "+tileAt(hover).name+
      (u && pieces && (!preview || !u.hidden || delay(u)<=turn)?" · "+actor(u).name+" / "+actor(u).role:"");
  }
  function locate(event) {
    const rect=canvas.getBoundingClientRect();
    const x=Math.floor((event.clientX-rect.left)*width()/rect.width);
    const y=Math.floor((event.clientY-rect.top)*height()/rect.height);
    return x>=0 && y>=0 && x<width() && y<height() ? [x,y] : null;
  }
  function move(cell){
    const unit=person(selected);
    if(!placing && !unit)return;
    if(at(cell))return toast("该格已有单位或预留增援。");
    const template=source.characters[placing?.character || unit.character];
    if(!allowed(cell,template.flies))return toast(template.name+" 无法部署在"+tileAt(cell).name+"上。");
    if(placing){
      const base=placing.character.slice(0,48);
      let i=1;
      while(person(base+"_"+i))i++;
      selected=base+"_"+i;
      draft.units.push({...placing,id:selected,cell});placing=null;
    } else {unit.cell=cell;selected=null;}
    remember();
  }
  function paint(cell) {
    const [x,y]=cell, [a,b]=stroke.last || cell;
    const steps=Math.max(1,Math.abs(x-a),Math.abs(y-b));
    for(let i=1;i<=steps;i++)draft.rows[Math.round(b+(y-b)*i/steps)][Math.round(a+(x-a)*i/steps)]=brush;
    stroke.last=cell;
  }
  canvas.oncontextmenu=e=>e.preventDefault();
  canvas.onpointerdown=e=>{
    if(locked || preview || stroke)return;
    const c=locate(e);if(!c)return;
    if(e.button===2 && mode==="paint") {
      brush=draft.rows[c[1]][c[0]];filter="used";refreshUI();return;
    }
    if(e.button!==0)return;
    notify();hover=c;
    if(marking) {
      if(!allowed(c))return toast("占领点必须可以步行到达。");
      draft.objective.cell=c;marking=false;remember();return;
    }
    if(mode==="events")return;
    if(mode==="deploy"){
      const u=at(c);
      if(!u || placing){move(c);return;}
      selected=u.id;pieces=true;
    }
    canvas.setPointerCapture(e.pointerId);
    stroke={start:c,pointer:e.pointerId};
    if(mode==="paint")paint(c);
    draw();
  };
  canvas.onpointermove=e=>{
    if(!draft || (stroke && e.pointerId!==stroke.pointer))return;
    const c=locate(e);if(same(hover,c))return;
    hover=c;
    if(stroke && mode==="paint" && c)paint(c);
    readout();draw();
  };
  canvas.onpointerleave=()=>{hover=null;readout();draw();};
  canvas.onpointerup=e=>{
    if(!stroke || e.pointerId!==stroke.pointer)return;
    const old=stroke;stroke=null;
    const c=locate(e);
    if(mode==="paint")remember();
    else if(c && !same(old.start,c))move(c);
    else refreshUI(true);
  };
  canvas.onlostpointercapture=()=>{if(stroke){stroke=null;remember();}};
  $("#edit").onclick=()=>open(current.chapters[0].id);
  $("#chapter").onchange=e=>open(e.target.value);
  $("#reload").onclick=()=>open(chapter);
  $("#back").onclick=async()=>{
    if(!discard())return;
    // Finish refreshing before accepting a new library selection. A late
    // response for the old folder must never replace the user's new choice.
    busy("正在刷新战役库…");
    await refresh(pack.folder).catch(e=>toast(e.message));
    root.hidden=true;document.body.classList.remove("editing");
    draft=image=source=null;
    busy("");
  };
  $("#save").onclick=save;
  $("#undo").onclick=()=>restore(history,future);
  $("#redo").onclick=()=>restore(future,history);
  $("#preview").onclick=()=>{if(preview){preview=false;eventFocus=null;refreshUI();}else setTurn(turn);};
  $("#turn").onchange=e=>setTurn(+e.target.value);
  $("#timeline").oninput=e=>setTurn(+e.target.value);
  $("#grid").onclick=()=>{grid=!grid;refreshMap();};
  $("#pieces").onclick=()=>{pieces=!pieces;refreshMap();};
  $("#fit").onclick=fit;
  for (const [id,d] of [["plus",8],["minus",-8]])$("#"+id).onclick=()=>{
    autoFit=false;size=Math.max(12,Math.min(96,Math.floor(4096/Math.max(width(),height())),size+d));draw();
  };
  for(const b of document.querySelectorAll("[data-mode]"))b.onclick=()=>setMode(b.dataset.mode);
  new ResizeObserver(()=>{if(autoFit)fit();}).observe($("#viewport"));
  window.addEventListener("beforeunload",e=>{
    if(draft && (dirty() || stroke)){e.preventDefault();e.returnValue=true;}
  });
  window.addEventListener("keydown",e=>{
    if(!draft || locked || stroke)return;
    if(e.key==="Escape"){notify();setMode(mode);return;}
    if(!e.ctrlKey && !e.metaKey)return;
    const key=e.key.toLowerCase();
    if(key==="s"){e.preventDefault();document.activeElement.blur();save();}
    if(e.target.tagName==="INPUT")return;
    if(key==="z" || key==="y"){
      e.preventDefault();
      if(key==="y" || e.shiftKey)restore(future,history);else restore(history,future);
    }
  });
  return {open};
})();
