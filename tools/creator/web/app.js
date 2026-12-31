"use strict";
const $ = selector => document.querySelector(selector);
const token = $('meta[name=lost]').content;
let packs = [], current, job = {}, repo, timer, toastTimer, pending = false;
let authoringOnly = false;
const actions = {create: "新建战役", clone: "复制战役", test: "一键测试", play: "启动战役", trial: "章节试玩"};
const goals = {rout: "全歼敌军", seize: "占领目标", survive: "坚守阵地"};

function toast(message) {
  $("#toast").textContent = message;
  $("#toast").hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => $("#toast").hidden = true, 5000);
}
async function api(action, fields = {}) {
  const response = await fetch("/api", {
    method: "POST", headers: {"Content-Type":"application/json", "X-Lost":token},
    body: JSON.stringify({action, ...fields})
  });
  const data = await response.json();
  if (!response.ok) throw Object.assign(Error(data.error || "请重新打开工坊。"), {code:data.code});
  return data;
}
function element(tag, text, style) {
  const item = document.createElement(tag);
  item.textContent = text;
  if (style) item.className = style;
  return item;
}
function show(pack) {
  current = pack;
  $("nav").replaceChildren(...packs.map(p => {
    const button = element("button", p.name);
    button.append(element("small", p.id || p.folder));
    button.setAttribute("aria-current", p === current);
    button.onclick = () => show(p);
    return button;
  }));
  $("#crumb").textContent = pack?.name || "欢迎";
  $("h1").textContent = pack?.name || "开始你的第一部战役";
  $("#key").textContent = pack?.id || "LOST";
  $("#stats").textContent = pack ? [pack.chapters.length+" 章",pack.characters+" 名角色",pack.skills+" 个技能"].join("　·　") : "点击「新建战役」开始创作";
  $("#total").textContent = pack ? pack.chapters.length + " 章" : "";
  $("#chapters").replaceChildren(...(pack?.chapters || []).map((ch,i) => {
    const row = element("div", "", "row");
    row.append(element("span", String(i+1).padStart(2,"0")),element("div", ch.name),element("small", goals[ch.goal] || ch.goal));
    const edit = element("button", "编辑地图");
    edit.onclick = () => mapEditor.open(ch.id);
    const buttons = element("div", "", "chapterActions");
    buttons.append(edit);
    if (!authoringOnly) {
      const trial = element("button", "试玩", "trialButton");
      trial.setAttribute("aria-label", "从本章试玩 · "+ch.name);
      trial.onclick = () => {
        $("#trialChapter").textContent = ch.name+" · "+(goals[ch.goal] || ch.goal);
        $("#trialStart").onclick = () => {
          $("#trial").close();
          run("trial", {folder:pack.folder, chapter:ch.id});
        };
        $("#trial").showModal();
      };
      buttons.append(trial);
    }
    row.append(buttons);
    return row;
  }));
  if (pack?.warning) $("#chapters").append(element("p", pack.warning, "fail"));
  render();
}
function render() {
  const busy = job.running || pending;
  for (const id of ["create","refresh","engine"]) $("#"+id).disabled = busy;
  for (const id of ["play","test","edit","assets","clone"]) $("#"+id).disabled = !current || busy;
  $("#edit").disabled ||= !current?.chapters.length;
  for (const button of document.querySelectorAll("#chapters button")) button.disabled = busy;
  for (const id of ["open","copy"]) $("#"+id).disabled = !current;
  for (const button of document.querySelectorAll("nav button")) button.disabled = busy;
  const task = job.folder === (current?.folder || "") ? job : {};
  const failed = task.ok === false;
  const state = failed ? "失败" : task.live ? "运行中" : task.running ? "进行中" : task.op === "test" ? "通过" : "完成";
  const label = task.op === "test" && authoringOnly ? "内容校验" :
    task.op === "test" && !task.running ? "上次测试" : actions[task.op];
  $("#status").textContent = task.op ? label + " · " + state : authoringOnly ? "独立创作版" : "测试流程";
  $("#status").className = failed ? "fail" : task.ok ? "done" : "";
  const chapterName = current?.chapters.find(ch => ch.id === task.chapter)?.name || task.chapter;
  const labels = task.op === "clone" ? ["复制章节和已绑定素材，校验新战役"] :
    task.op === "create" ? ["生成并校验首章"] :
    authoringOnly ? ["校验格式、引用、地形和已绑定的素材"] :
    ["校验内容并编译战役","检查 Godot 与项目资源",task.op === "play" ? "进入战役标题" :
      task.op === "trial" ? "临时试玩 · "+chapterName : "进入首章，保存后重新读档"];
  $("#steps").replaceChildren(...labels.map((label,i) => {
    const done = task.ok || task.live || i < task.stage;
    const now = !done && !task.ok && i === task.stage;
    const row = element("div", "", "step " + (done ? "done" : now ? failed ? "fail" : "active" : ""));
    row.append(element("span", done ? "✓" : now ? failed ? "!" : "◈" : "○"),label);
    return row;
  }));
  $("#detail").className = failed ? "fail" : "";
  const elapsed = task.running ? Math.max(0, Math.floor(Date.now()/1000-task.start)) : 0;
  const importing = task.running && task.importing ?
    task.detail+" · 任务已用时 "+Math.floor(elapsed/60)+" 分 "+elapsed%60+" 秒。首次导入可能需要几分钟，请保留启动窗口。" : "";
  $("#detail").textContent = task.error?.split("\n")[0] || importing || task.detail ||
    (task.running ? "已用时 " + elapsed + " 秒，请稍候…" :
      task.ok && task.op === "clone" ? "已选中新副本，原战役和存档保持不变。" :
      authoringOnly ? "使用精简资源目录和色块地图。请将战役文件夹复制到完整工程的 examples/content 目录后试玩。" :
      task.ok && task.op === "create" ? "首章已就绪，可以启动或测试。" :
      task.ok ? "用时 " + Math.round(task.end-task.start)+" 秒" : "测试使用临时存档，不影响你的游戏进度。");
  $("#log").hidden = !task.op;
  $("pre").textContent = [task.error,task.log].filter(Boolean).join("\n") || "等待输出…";
}
async function refresh(folder) {
  const data = await api("list");
  authoringOnly = data.authoring_only;
  if (authoringOnly) {
    $("#play").hidden = true;
    $("#engine").hidden = true;
    $("#test").textContent = "◇　校验内容";
    $(".brand div div").textContent = "独立创作版";
  }
  repo = data.root;
  packs = data.packs;
  job = data.job;
  $("#engine span").textContent = data.engine ? "已找到 Godot" : "未找到 Godot";
  $("#engine i").className = data.engine ? "ready" : "";
  $("#engine").title = data.engine || "请选择 Godot 4.8";
  show(packs.find(p => p.folder === (job.running ? job.folder : folder || job.folder)) || packs[0]);
}
function schedule() {
  clearTimeout(timer);
  timer = setTimeout(poll, job.running ? 700 : 20000);
}
async function poll() {
  try {
    const previous = job;
    job = await api("status");
    if (previous.running && !job.running || job.start !== previous.start) await refresh(job.folder);
    else render();
  } catch {
    toast("工坊连接已断开，请重新双击 LostCreator。");
  } finally { schedule(); }
}
async function run(action, fields) {
  if (pending || job.running) return;
  pending = true;
  render();
  clearTimeout(timer);
  try {
    await api(action, {folder:current?.folder || "", ...fields});
    await refresh(["create","clone"].includes(action) ? undefined : current?.folder);
  } catch(e) { toast(e.message); }
  finally { pending = false; render(); schedule(); }
}
function campaignForm(original=null) {
  const form=$("#new form");
  form.reset();
  $("#new h2").textContent=original ? "复制为新战役" : "新建战役";
  $("#new p").textContent=original ?
    "从《"+original.name+"》复制 "+original.chapters.length+" 章、清单内的内容和已绑定素材。使用新的战役 ID，不复制存档和其他文件。" :
    authoringOnly ? "从一章示例开始，随时修改标题、地图和剧情。" : "从可玩的第一章开始。你可以随时修改标题、地图和剧情。";
  $("#new .primary").textContent=original ? "创建副本" : "创建战役";
  if(original)form.elements.title.value=original.name.slice(0,115)+" · 副本";
  form.onsubmit=event=>{
    event.preventDefault();
    $("#new").close();
    const fields=Object.fromEntries(new FormData(form));
    if(original)fields.folder=original.folder;
    run(original?"clone":"create",fields);
  };
  $("#new").showModal();
  form.elements.title.select();
}
$("#create").onclick=()=>campaignForm();
$("#clone").onclick=()=>campaignForm(current);
for (const button of document.querySelectorAll(".cancel")) button.onclick = () => button.closest("dialog").close();
for (const action of ["play","test"]) $("#"+action).onclick = () => run(action);
$("#refresh").onclick = () => refresh(current?.folder).catch(e => toast(e.message));
$("#engine").onclick = () => run("engine", {});
$("#open").onclick = () => api("open",{folder:current.folder}).catch(e => toast(e.message));
$("#log").onclick = () => $("#logs").showModal();
async function copy(button, text) {
  const old = button.textContent;
  try { await navigator.clipboard.writeText(text); button.textContent = "已复制 ✓"; }
  catch { button.textContent = "请允许剪贴板访问"; }
  setTimeout(() => button.textContent = old, 1800);
}
$("#copylog").onclick = () => copy($("#copylog"), $("pre").textContent);
$("#copy").onclick = () => copy($("#copy"), [
  "请在本地 Lost 项目 " + repo + " 中协助我创作一部原创战棋战役。",
  authoringOnly ? "先读 README.md 和 schemas 下的相关规范，只使用精简目录已有的资源 ID。" :
    "先读 AGENTS.md、.agents/skills/lost-content-authoring/SKILL.md 和 docs/content/README.md。",
  "只修改 examples/content/" + current.folder + "/ 中的源 JSON，保留战役 ID。不要改旧战役、引擎、真实存档或手写生成物。",
  authoringOnly ? "运行 python tools/content/validate.py examples/content/"+current.folder+"，说明结果。此处不含游戏运行环境。" :
    "完成后按文档校验并复核编译结果，说明改动、测试结果和未验证内容。我会在战役工坊试玩。",
  "我的故事和玩法要求："
].join("\n"));
refresh().then(schedule).catch(e => toast(e.message));
