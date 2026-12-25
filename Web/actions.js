let toastTimer, currentSpeech;
function toast(message) {
  const element=$("#toast");
  element.textContent=message;
  element.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer=setTimeout(()=>element.classList.remove("show"),2600);
}
function stopVoice(){
  if ("speechSynthesis" in window) speechSynthesis.cancel();
  currentSpeech=null;
}
function say(text) {
  if(!("speechSynthesis" in window))return toast("此浏览器不支持朗读，请参考音标。");
  stopVoice();
  const voices=speechSynthesis.getVoices().filter(v=>v.localService&&/^en[-_]/i.test(v.lang));
  if(!voices.length)return toast("未找到本机英语语音，可在系统设置中添加。");
  const speech=new SpeechSynthesisUtterance(text);
  speech.voice=voices.find(v=>/^en[-_]GB/i.test(v.lang))||voices[0];
  speech.lang=speech.voice.lang;
  speech.rate=text.includes(" ")?0.88:0.78;
  speech.onerror=e=>{
    if(!["canceled","interrupted"].includes(e.error)) toast("朗读未完成，请检查本机英语语音。");
  };
  currentSpeech=speech;
  speechSynthesis.speak(speech);
}
if("speechSynthesis" in window) speechSynthesis.getVoices();
function clearFace(){stopVoice();ui.reveal=false;ui.answer="";}
function changePage(name) {
  clearFace();ui.page=name;ui.round=null;draw();
}
function begin(ids,title,cloze=false) {
  if(!ids.length)return toast("这里暂时还没有单词。");
  clearFace();ui.round={ids:[...ids],index:0,title,cloze,scores:[]};draw();
}
function reveal(){
 if(ui.reveal||!activeWord())return;
 ui.reveal=true;draw();
}
function rate(n) {
  if(!ui.reveal)return;
  const id=activeWord().term, before=Trail.today(), record=Trail.grade(id,n);
  if(ui.round){ui.round.scores.push(n);ui.round.index++;}
  clearFace();
  draw();
  if(before<Trail.book.goal&&Trail.today()>=Trail.book.goal)toast("今日新词目标已完成，可以去复习了。");
  else toast(id+"  ·  "+dateText(record.due)+" 复习");
}
function chooseGoal(){
 const prefs=$("#prefs");
 prefs.innerHTML=`<div class="row"><h2 id="prefs-title">每天学几个新词？</h2><button class="symbol" aria-label="关闭" data-close>${icon("close")}</button></div>
   <p>只调整每日目标，保留所有记录。</p><div class="goals">${Trail.goals.map(n=>`<button class="${n===Trail.book.goal?'solid':'light'}" data-plan="${n}">${n} 个</button>`).join("")}</div>`;
 prefs.showModal();
}
function replaceText(text) {
 ui.passage=text.slice(0,6000);ui.hits=[];ui.picks.clear();ui.readMsg="";
 $("#passage").value=ui.passage; $("#chars").textContent=ui.passage.length+" / 6000";
 $("[data-extract]").disabled=!ui.passage.trim();
}
function extract(prefix=""){
 ui.hits=Trail.matches(ui.passage);ui.picks=new Set(ui.hits);
 ui.readMsg=prefix+(ui.hits.length?"匹配到 "+ui.hits.length+" 个词条，请对照原文确认。":"没有命中本地词库，请校正文字或换一段英文。");
 showHits();
}
function waitForInput(value) {
 ui.busy=value;
 $("#app").inert=value;
 $("header").inert=value;
 $("body").classList.toggle("busy",value);
}
async function readImage(file) {
 if(!file||ui.busy)return;
 waitForInput(true);
 ui.readMsg="正在启动本机识别…";showHits();
 try {
   const text=await PhotoReader.recognize(file,p=>$("#msg").textContent="正在识别英文　"+p+"%");
   if(!text)throw new Error("这张图片中没有读到文字，请换一张清晰的照片。");
   replaceText(text);
   extract("图像识别完成。");
   toast("已识别，匹配到 "+ui.hits.length+" 个词条。");
 } catch(e) {
   ui.readMsg=e instanceof Error&&/[\u4e00-\u9fa5]/.test(e.message)?e.message:"图片识别未完成，请尝试示例原文或粘贴文字。";
   showHits();toast(ui.readMsg);
 } finally {waitForInput(false);}
}
async function fetchPacket() {
 const timer=new AbortController();
 const timeout=setTimeout(()=>timer.abort(),9000);
 try {
   const url=new URL(ui.address);
   if(url.username||url.password||url.hash||url.search||
     !(url.protocol==="https:"||url.protocol==="http:"&&["127.0.0.1","localhost"].includes(url.hostname)))throw new Error();
   ui.readMsg="正在读取课堂材料…";showHits();waitForInput(true);
   const response=await fetch(url,{credentials:"omit",cache:"no-store",redirect:"error",referrerPolicy:"no-referrer",signal:timer.signal});
   if(response.status!==200||!/^application\/json\b/i.test(response.headers.get("content-type")||""))throw new Error();
   const reader=response.body.getReader(), bytes=new Uint8Array(32768);
   let size=0;
   while(true){
     const {done,value}=await reader.read();if(done)break;
     if(size+value.length>bytes.length){await reader.cancel();throw new Error();}
     bytes.set(value,size);size+=value.length;
   }
   const packet=JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(bytes.subarray(0,size)));
   if(!Trail.packet(packet))throw new Error();
   Trail.save(b=>{b.cache={title:packet.title,text:packet.text};});
   replaceText(packet.text);draw(false);extract("已获取 "+packet.title+"。");
   toast("课堂材料已载入");
 }catch{
   ui.readMsg="未能获取有效材料，请检查地址或服务。原有缓存已保留。";showHits();toast("读取失败，已保留原有材料。");
 }finally{clearTimeout(timeout);waitForInput(false);}
}
function act(button) {
 if(ui.busy)return;
 const data=button.dataset;
 if("nav" in data){changePage(data.nav);return;}
 if("shelf" in data){ui.filter=data.shelf;ui.search="";changePage("shelf");return;}
 if("goal" in data){chooseGoal();return;}
 if("close" in data){$("#prefs").close();return;}
 if("plan" in data){$("#prefs").close();Trail.save(b=>b.goal=Number(data.plan));draw(false);toast("每天学习 "+data.plan+" 个新词");return;}
 if("star" in data){
   Trail.toggleStar(data.star);
   const pressed=Trail.book.stars.includes(data.star);
   if(ui.page==="shelf"&&!ui.round)showList();else draw(false);
   toast(pressed?"已加入收藏":"已取消收藏");return;
 }
 if("say" in data){say(activeWord()[data.say]);return;}
 if("reveal" in data){reveal();return;}
 if("rate" in data){rate(Number(data.rate));return;}
 if("mode" in data){ui.cloze=data.mode==="cloze";draw(false);return;}
 if("run" in data){
   const runs={all:[Trail.learned(),"复习已学词",ui.cloze],due:[Trail.learned(Date.now()),"到期复习",ui.cloze],
     weak:[Trail.weak(),"巩固易忘词",ui.cloze],shelf:[Trail.search(ui.filter,ui.search),"词库练习",false]};
   begin(...runs[data.run]);return;
 }
 if("single" in data){begin([data.single],"单词练习",ui.page==="review"&&ui.cloze);return;}
 if("end" in data){changePage(ui.page);return;}
 if("filter" in data){ui.filter=data.filter;draw(false);return;}
 if("unclip" in data){Trail.save(b=>{b.clips=b.clips.filter(x=>x!==data.unclip);});showList();toast("已移出摘词，学习记录保留。");return;}
 if("photo" in data){$("#file").click();return;}
 if("camera" in data){$("#camera").click();return;}
 if("sample" in data){readImage(new Blob([PhotoReader.bytes(media.sample)],{type:"image/png"}));return;}
 if("text" in data){replaceText(media.passage);extract();return;}
 if("clear" in data){replaceText("");showHits();return;}
 if("extract" in data){extract();return;}
 if("pick" in data){
    const list=$(".picklist"),top=list.scrollTop;
    if(ui.picks.has(data.pick))ui.picks.delete(data.pick);else ui.picks.add(data.pick);
    showHits();$(".picklist").scrollTop=top;
    $('[data-pick="'+data.pick+'"]').focus({preventScroll:true});return;
 }
 if("select" in data){ui.picks=ui.picks.size===ui.hits.length?new Set():new Set(ui.hits);showHits();return;}
 if("collect" in data){
   const ids=ui.hits.filter(k=>ui.picks.has(k)), added=Trail.collect(ids);
   begin(ids,"阅读摘词");toast("已新增 "+added+" 个摘词，共选中 "+ids.length+" 个。");return;
 }
 if("fetch" in data){fetchPacket();return;}
 if("cache" in data){replaceText(Trail.book.cache.text);extract("已读取缓存。");return;}
}
document.addEventListener("click",e=>{
 const button=e.target.closest("button");if(!button||button.disabled)return;
 try{act(button);}catch(err){toast(err.message);}
});
document.addEventListener("input",e=>{
 const t=e.target;
 switch(t.id){
  case "search":ui.search=t.value;showList();break;
  case "passage":ui.passage=t.value;ui.hits=[];ui.picks.clear();ui.readMsg="";
    $("#chars").textContent=t.value.length+" / 6000";$("[data-extract]").disabled=!t.value.trim();showHits();break;
  case "source":ui.address=t.value;break;
  case "spelling":ui.answer=t.value;break;
 }
});
document.addEventListener("toggle",e=>{if(e.target.id==="online")ui.online=e.target.open;},true);
document.addEventListener("change",e=>{
 const t=e.target;
 if(t.id==="topic"){
   try{Trail.save(b=>b.topic=t.value);clearFace();draw();}catch(error){t.value=Trail.book.topic;toast(error.message);}
 }
 if(t.id==="file"||t.id==="camera"){readImage(t.files[0]);t.value="";}
});
document.addEventListener("keydown",e=>{
 if(e.isComposing||e.altKey||e.ctrlKey||e.metaKey||e.repeat||$("#prefs").open||ui.busy)return;
 if(e.target.id==="spelling"&&e.key==="Enter"){e.preventDefault();reveal();return;}
 if(["TEXTAREA","INPUT","SELECT"].includes(e.target.tagName))return;
 if(e.key==="Escape"&&ui.round){changePage(ui.page);return;}
 if((!ui.round&&ui.page!=="learn")||!activeWord())return;
 try{
  if(e.code==="Space"&&!ui.reveal&&e.target.tagName!=="BUTTON"){e.preventDefault();reveal();}
  if(e.key.toLowerCase()==="s"&&(!ui.round?.cloze||ui.reveal))say(activeWord().term);
  if(ui.reveal&&["1","2","3"].includes(e.key))rate(Number(e.key)-1);
 }catch(err){toast(err.message);}
});
document.addEventListener("visibilitychange",()=>{if(document.hidden)stopVoice();});
let dayKey=Trail.day(Date.now()),dueCount=Trail.learned(Date.now()).length;
setInterval(()=>{
 const today=Trail.day(Date.now()),due=Trail.learned(Date.now()).length;
 if(!ui.busy&&!$("#prefs").open&&(today!==dayKey||due!==dueCount)&&
   !ui.round&&["learn","review"].includes(ui.page)){
   dayKey=today;dueCount=due;draw(false);
 }
},10000);
draw();
