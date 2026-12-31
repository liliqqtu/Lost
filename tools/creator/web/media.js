"use strict";

(() => {
  const dialog=$("#media"), list=$("#slots"), sample=$("#sample"), audio=$("#sample audio"), img=$("#sample img");
  const credit=$("#credit"), status=$("#mediaStatus"), chooser=$("#mediaFile"), archive=$("#packFile");
  let pack, state, key, file, label, url, busy=false, modified=false;
  const selected=()=>state.catalog[key];

  function message(text,failed=false){
    status.textContent=text;
    status.classList.toggle("fail",failed);
  }
  async function perform(text,action){
    if(busy)return;
    busy=true;message(text);
    $(".media-body").inert=$(".media-head").inert=true;
    try{await action();}
    catch(e){message(e.message || String(e),true);}
    finally{
      busy=false;$(".media-body").inert=$(".media-head").inert=false;
    }
  }
  async function transfer(action,fields={},body=null){
    const data={action,folder:pack.folder,revision:state?.revision || "",key,...fields};
    const headers={"X-Lost":token,"Content-Type":body?"application/octet-stream":"application/json"};
    if(body)headers["X-Upload"]=encodeURIComponent(JSON.stringify(data));
    const r=await fetch(body?"/upload":"/api",{method:"POST",headers,body:body||JSON.stringify(data)});
    if(!r.ok)throw Error((await r.json()).error || "资源请求失败");
    if(action==="get_media" || action==="export_media")return r.blob();
    return r.json();
  }
  function clear(){
    audio.pause();audio.removeAttribute("src");audio.load();img.removeAttribute("src");
    if(url)URL.revokeObjectURL(url);
    url=null;file=null;label="";
    img.hidden=audio.hidden=true;sample.classList.remove("art");
    $("#sample span").hidden=false;
  }
  function preview(blob,name){
    clear();file=blob;label=name;
    $("#fileName").textContent=label;
    url=URL.createObjectURL(blob);
    if(selected().size){
      $("#sample span").hidden=true;sample.classList.add("art");img.hidden=false;img.src=url;
    }else{
      $("#sample span").textContent=selected().name+"　·　试听";
      audio.hidden=false;audio.src=url;audio.loop=key.endsWith("_music");
    }
  }
  function changed(value){
    modified=value;
    $("#applyMedia").disabled=!value || !file;
    $("#resetMedia").disabled=!state.slots[key];
  }
  function discard(){return !modified || confirm("放弃当前未应用的素材或署名修改？");}
  function renderList(){
    const scroll=list.scrollTop;
    list.replaceChildren();
    const groups=[["战役封面",k=>k==="cover"],["章节对白背景",k=>k.startsWith("backdrop.")],
      ["角色立绘",k=>k.startsWith("portrait.")],["地图图集",k=>k.startsWith("atlas.")],
      ["背景音乐",k=>k.endsWith("_music")],["音效",k=>k.endsWith("_sound")]];
    for(const [title,match] of groups){
      const keys=Object.keys(state.catalog).filter(match);
      if(!keys.length)continue;
      list.append(element("h4",title));
      for(const k of keys){
        const b=element("button",state.catalog[k].name,state.slots[k]?"bound":"");
        b.dataset.slot=k;b.title=k;b.setAttribute("aria-pressed",key===k);
        b.onclick=()=>{
          if(k===key || !discard())return;
          perform("读取素材…",()=>select(k));
        };
        list.append(b);
      }
    }
    list.scrollTop=scroll;
    const n=Object.keys(state.slots).length;
    $("#exportMedia").disabled=!n;
    $("#usage").textContent=n+" 项 · "+(state.size/1048576).toFixed(2)+" / 64 MiB";
  }
  async function select(k){
    key=k;clear();renderList();
    const spec=selected(), item=state.slots[k];
    const picture=!!spec.size;
    $("#slotName").textContent=spec.name;
    $("#slotSpec").textContent=picture?spec.size.join(" × ")+" px":"PCM · "+spec.seconds+" 秒以内";
    $("#slotHint").textContent=k.startsWith("atlas.")?"需与原图集尺寸和格位一致，保留通行规则。地图编辑器和游戏使用同一图集。":
      k.startsWith("portrait.")?"建议透明背景，人物朝左。画面等比缩放，留白透明，左侧立绘自动镜像。":
      picture?"按 3∶2 居中裁切，不拉伸。预览为实际导入画面。":
      "可选浏览器能播放的 WAV、MP3、OGG 等。自动转为 22.05 kHz 单声道，音乐会循环。";
    $("#sample span").textContent=picture?"选择 PNG、JPEG 或 WebP 图片":"选择本地音频";
    $("#fileName").textContent="当前使用默认设置";
    chooser.accept=picture?"image/png,image/jpeg,image/webp":"audio/*";
    credit.value=item?.credit||"";credit.disabled=!item;
    changed(false);
    if(item){
      const blob=await transfer("get_media");
      preview(blob.slice(0,blob.size,picture?"image/png":"audio/wav"),item.label);
    }
    message(item?"已应用 · "+k:"选择文件后可先预览，再应用到当前战役。");
  }
  async function picture(input,[w,h]){
    if(!["image/png","image/jpeg","image/webp"].includes(input.type))throw Error("请选择 PNG、JPEG 或 WebP 图片。");
    const bitmap=await createImageBitmap(input);
    try{
      const atlas=key.startsWith("atlas.");
      if(atlas && (bitmap.width!==w || bitmap.height!==h))throw Error("图集尺寸必须为 "+w+" × "+h+"。");
      const fit=key.startsWith("portrait.")?Math.min:Math.max;
      const scale=fit(w/bitmap.width,h/bitmap.height);
      const c=element("canvas","");c.width=w;c.height=h;
      const ctx=c.getContext("2d");
      ctx.imageSmoothingEnabled=scale<1;
      const a=Math.round(bitmap.width*scale),b=Math.round(bitmap.height*scale);
      ctx.drawImage(bitmap,Math.floor((w-a)/2),Math.floor((h-b)/2),a,b);
      return await new Promise((resolve,reject)=>c.toBlob(blob=>blob?resolve(blob):reject(Error("图片转换失败")),"image/png"));
    }finally{bitmap.close();}
  }
  async function sound(input,seconds){
    const rate=22050;
    const context=new OfflineAudioContext(1,1,rate);
    let data;
    try{data=await context.decodeAudioData(await input.arrayBuffer());}
    catch{throw Error("浏览器无法解码该声音，请尝试 WAV 或 MP3。");}
    if(data.duration>seconds)throw Error("时长超过 "+seconds+" 秒，请先剪短。");
    const frames=data.length;
    const buffer=new ArrayBuffer(44+frames*2),out=new DataView(buffer);
    const tag=(offset,str)=>[...str].forEach((ch,i)=>out.setUint8(offset+i,ch.charCodeAt(0)));
    const u16=(offset,x)=>out.setUint16(offset,x,true);
    const u32=(offset,x)=>out.setUint32(offset,x,true);
    tag(0,"RIFF");u32(4,buffer.byteLength-8);tag(8,"WAVE");tag(12,"fmt ");u32(16,16);
    u16(20,1);u16(22,1);u32(24,rate);u32(28,rate*2);u16(32,2);u16(34,16);tag(36,"data");u32(40,frames*2);
    const tracks=Array.from({length:data.numberOfChannels},(_,i)=>data.getChannelData(i));
    for(let i=0;i<frames;i++){
      let value=0;
      for(const samples of tracks)value+=samples[i];
      out.setInt16(44+2*i,Math.round(32767*Math.min(1,Math.max(-1,value/tracks.length))),true);
    }
    return new Blob([buffer],{type:"audio/wav"});
  }
  $("#assets").onclick=()=>{
    pack=current;state=null;modified=false;list.replaceChildren();clear();
    $("#binding").hidden=true;
    $("#importMedia").disabled=$("#exportMedia").disabled=true;
    $("#usage").textContent="";
    $("#mediaCampaign").textContent=pack.name;
    dialog.showModal();
    perform("读取资源包…",async()=>{
      state=await api("media",{folder:pack.folder});
      $("#binding").hidden=false;
      $("#importMedia").disabled=false;
      await select("cover");
    });
  };
  dialog.oncancel=e=>{if(busy || !discard())e.preventDefault();};
  dialog.onclose=()=>{clear();modified=false;};
  $("#closeMedia").onclick=()=>{if(discard())dialog.close();};
  $("#chooseMedia").onclick=()=>{chooser.value="";chooser.click();};
  chooser.onchange=()=>perform("转换中…",async()=>{
    const input=chooser.files[0];if(!input)return;
    if(input.size>48*1024*1024)throw Error("源文件请控制在 48 MiB 以内。");
    const spec=selected();
    const blob=spec.size?await picture(input,spec.size):await sound(input,spec.seconds);
    preview(blob,input.name.slice(0,180));credit.disabled=false;credit.value="";
    changed(true);message("预览中 · 尚未保存");
  });
  credit.oninput=()=>changed(true);
  $("#applyMedia").onclick=()=>perform("校验并保存…",async()=>{
    state=await transfer("set_media",{label,credit:credit.value.trim()},file);
    changed(false);renderList();message("已应用 · 下次启动战役时生效");
  });
  $("#resetMedia").onclick=()=>{
    if(!confirm("取消此项自定义素材，恢复默认表现？"))return;
    perform("恢复中…",async()=>{
      state=await transfer("reset_media");await select(key);message("已恢复默认设置");
    });
  };
  $("#exportMedia").onclick=()=>perform("生成 ZIP…",async()=>{
    const blob=await transfer("export_media");
    const link=element("a","");link.href=URL.createObjectURL(blob);link.download=pack.id+"-media.zip";
    link.click();setTimeout(()=>URL.revokeObjectURL(link.href),30000);
    message("已导出应用过的素材与署名，不包含游戏或存档。");
  });
  $("#importMedia").onclick=()=>{archive.value="";archive.click();};
  archive.onchange=()=>{
    const input=archive.files[0];if(!input)return;
    if(!confirm("用此 ZIP 替换《"+pack.name+"》的资源配置？原清单会备份。"))return;
    perform("校验压缩包…",async()=>{
      if(input.size>64.5*1024*1024)throw Error("资源包过大。");
      state=await transfer("import_media",{},input);
      await select("cover");message("已导入 · 下次启动战役时生效");
    });
  };
})();
