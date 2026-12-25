const $=s=>document.querySelector(s);
const esc=s=>String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const iconPaths={
  book:"M12 6C9 4 7 4 2 4v15c4 0 7 0 10 2 3-2 6-2 10-2V4c-5 0-7 0-10 2v15",
  cards:"M7 7h13a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1M3 17V5a2 2 0 0 1 2-2h12M10 12h7m-7 4h4",
  clock:"M3 4v5h5M3.5 9a9 9 0 1 1 0 6M12 7v5l3.5 2.5",
  scan:"M3 8V4a1 1 0 0 1 1-1h4m8 0h4a1 1 0 0 1 1 1v4m0 8v4a1 1 0 0 1-1 1h-4M8 21H4a1 1 0 0 1-1-1v-4M7 9h10M7 13h10M7 17h6",
  shelf:"M4 4v16m5-16v16m4-15 2-1 5 15-3 1z",
  bookmark:"M5.5 5A2 2 0 0 1 7.5 3h9a2 2 0 0 1 2 2v16L12 16.8 5.5 21Z",
  sound:"M3 9h4l5-4v14l-5-4H3ZM16 8q4 4 0 8M19 5q7 7 0 14",
  arrow:"M4 12h16m-7-7 7 7-7 7", down:"m6 9 6 6 6-6", right:"m9 5 7 7-7 7", back:"M20 12H4m7-7-7 7 7 7",
  flip:"M3 10a9 9 0 0 1 15-5l2 2m0-5v5h-5m6 7a9 9 0 0 1-15 5l-2-2m0 5v-5h5",
  settings:"M3 7h5a3 3 0 1 1 6 0 3 3 0 0 1-6 0m6 0h7M3 17h10a3 3 0 1 1 6 0 3 3 0 0 1-6 0m6 0h2",
  check:"m4 12 5 5L20 6", close:"M5 5l14 14M5 19 19 5",
  leaf:"M4 20 15 9m-9 9C-1 3 14 6 20 3c-1 8-1 20-14 15Z",
  search:"M17 17l4 4M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0",
  cloud:"M6 18c-6-1-5-10 1-10 2-7 12-6 12 2 5 0 5 8 0 8M12 10v11m-4-4 4 4 4-4",
  pen:"m5 14 11-11 5 5L10 19l-7 2zm8-8 5 5",
  camera:"M3 6h5l2-3h4l2 3h5v14H3zM16 13a4 4 0 1 1-8 0 4 4 0 0 1 8 0",
  image:"M3 4h18v16H3zM3 17l6-6 5 5 3-3 4 4M17 8a1.3 1.3 0 1 1-2.6 0A1.3 1.3 0 0 1 17 8",
  chart:"M4 20v-6m5 6V9m5 11V5m5 15V3",cup:"M7 3h10v6c0 9-10 9-10 0ZM7 5H3c0 4 1 6 5 6m9-6h4c0 4-1 6-5 6M12 16v5m-5 0h10"
};
const icon=(name,size=20,fill=false)=>`<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="${fill?'currentColor':'none'}" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"><path d="${iconPaths[name]}"/></svg>`;
const navs=[["learn","cards","学新词"],["review","clock","复习"],["read","scan","阅读摘词"],["shelf","shelf","词库"]];
const groups=[["all","全部"],["learned","已学"],["stars","收藏"],["clips","摘词"],["weak","需巩固"]];
const scores=["忘了","模糊","记住了"];
const ui={page:"learn",round:null,reveal:false,answer:"",cloze:true,filter:"all",search:"",
  passage:"",hits:[],picks:new Set(),readMsg:"",busy:false,online:false,address:"http://127.0.0.1:8734/reading.json"};
const activeWord=()=>ui.round?Trail.wordMap.get(ui.round.ids[ui.round.index]):Trail.fresh()[0];
function dateText(time) {
  if(time<=Date.now()) return "已到期";
  const x=new Date(time), t=x.toLocaleTimeString("zh-CN",{hour12:false,hour:"2-digit",minute:"2-digit"});
  return (Trail.day(time)===Trail.day(Date.now())?"今天":(x.getMonth()+1)+" 月 "+x.getDate()+" 日")+" "+t;
}
function interval(rating,old) {
  const m=Trail.schedule(old,rating);
  return (old?.due===m.due)?"按原计划":m.stage===0?"10 分钟":Trail.delays[m.stage]+" 天";
}
function starred(id,masked=false) {
  const yes=Trail.book.stars.includes(id);
  return `<button class="symbol save ${yes?'marked':''}" aria-label="${yes?'取消收藏':'收藏'}${masked?'':' '+id}" title="${yes?'取消收藏':'收藏单词'}" aria-pressed="${yes}" data-star="${id}">${icon("bookmark",23,yes)}</button>`;
}
function daily() {
  const now=Date.now(), book=Trail.book, n=Trail.today(), goal=book.goal, done=book.reviews[Trail.day(now)]||0;
  return `<section class="box daily">
    <div class="row"><h2>今日学习</h2><button class="mini" data-goal>${icon("settings",16)} 调整目标</button></div>
    <div class="plan"><div class="donut" style="--p:${Math.min(100,100*n/goal)}%"><span><b>${n}</b><small>/ ${goal}</small></span></div>
      <div class="plantext"><b>${n>=goal?"今天的目标已达成":"还差 "+(goal-n)+" 个新词"}</b><p>${n>=goal?"去复习今天学过的词吧":"今天已复习 "+done+" 次"}</p></div>
    </div>
    <div class="level"><button data-nav="review"><span>到期复习</span><b>${Trail.learned(now).length}</b></button>
    <button data-shelf="learned"><span>累计已学</span><b>${Trail.learned().length}</b></button>
    <button data-shelf="stars"><span>我的收藏</span><b>${book.stars.length}</b></button></div>
  </section>`;
}
function readInvite() {
 return `<button class="promo" data-nav="read">
   <span class="promohead">${icon("scan",24)} 阅读摘词</span>
   <span class="promoline">从阅读段落中提取词卡，<br>带着语境记新词。</span>
   <span class="promobtn">试读一段 ${icon("arrow",18)}</span>
   <svg viewBox="0 0 146 170" class="art" aria-hidden="true">
    <g transform="rotate(-14 80 80)"><rect x="22" y="30" width="96" height="131" rx="9" fill="#609987"/>
    <rect x="34" y="20" width="96" height="131" rx="9" fill="#e4e5cc"/><path d="M109 20v35l-8-6-8 6V20" fill="#efad53"/>
    <path d="M51 45h28m-28 9h19M51 73h60m-60 12h50m-50 12h57m-57 12h32m-32 12h47" fill="none" stroke="#709986" stroke-linecap="round" stroke-width="4"/>
    <path d="M50 85h30m3 12h25" stroke="#efad53" stroke-width="7" opacity=".86"/></g>
    <circle cx="64" cy="99" r="33" fill="#d6ebe0" fill-opacity=".32" stroke="#103e35" stroke-width="7"/>
    <path d="m86 125 35 36" stroke="#103e35" stroke-width="12" stroke-linecap="round"/>
   </svg>
  </button>`;
}
function themeChoice() {
 return `<label class="select">${icon("book",18)} <select id="topic" aria-label="选择主题">${["",...Trail.topics].map(t=>`<option value="${t}" ${Trail.book.topic===t?'selected':''}>${t||"全部主题"}</option>`).join("")}</select>${icon("down",16)}</label>`;
}
function card(word,cloze=false) {
 const w=word, pass=ui.answer.trim().toLowerCase()===w.term;
 const sound=`<button class="voice" title="朗读单词" aria-label="朗读单词" data-say="term">${icon("sound",21)}</button>`;
 const wordHeading=`<div class="word"><h2 lang="en" style="--len:${Math.max(w.term.length,8)}">${w.term}</h2><div><span lang="en">/${w.ipa}/</span>${sound}</div></div>`;
 const prompt=`<div class="prompt"><p class="eyebrow">语境填空 · ${w.term.length} 个字母</p><p lang="en">${esc(w.example.replace(new RegExp("\\b"+w.term+"\\b","i")," ________ "))}</p><input id="spelling" placeholder="输入英文单词" spellcheck="false" maxlength="60" autocomplete="off" autocapitalize="off" aria-label="输入英文单词" value="${esc(ui.answer)}"></div>`;
 const sentence=w.example.replace(new RegExp("\\b"+w.term+"\\b","i"),s=>"<mark>"+s+"</mark>");
 const back=`<div class="definition">
  ${cloze&&ui.answer.trim()?`<p class="verdict ${pass?'right':''}">${pass?'拼写正确':'你的答案为 '+esc(ui.answer.trim())+'，请对照上方拼写'}</p>`:''}
  <h3><i>${w.pos}</i> ${w.meaning}</h3>
  <div class="expression" lang="en">${w.phrase}</div>
  <div class="sentence"><p lang="en">${sentence}</p><button class="voice" aria-label="朗读例句" title="朗读例句" data-say="example">${icon('sound',19)}</button></div>
  <p class="translation">${w.translation}</p></div>`;
 return `<article class="card ${ui.reveal?'revealed':'front'} ${cloze?'cloze':''}">
  <div class="corners"><span>${w.topic}</span>${starred(w.term,cloze&&!ui.reveal)}</div>
  ${cloze&&!ui.reveal?prompt:wordHeading}
  ${ui.reveal?back:`<img class="view" src="${media.landscape}" alt="">`}
  </article>
  <div class="cardact">${ui.reveal?`<div class="ratings">${scores.map((label,i)=>`<button data-rate="${i}">${label}<small>${interval(i,Trail.book.records[w.term])}</small></button>`).join("")}</div>`:
    `<button class="solid flip" data-reveal>${icon(cloze?"check":"flip",21)} ${cloze?"核对答案":"翻卡看释义"}</button>`}</div>
  <div class="keyboard">${ui.reveal?'<kbd>1</kbd><kbd>2</kbd><kbd>3</kbd> 自评本次记忆':cloze?'<kbd>Enter</kbd> 核对答案':'<kbd>Space</kbd> 翻卡　<kbd>S</kbd> 朗读单词'}</div>`;
}
function learn() {
 const w=activeWord(), n=Trail.fresh().length;
 return `<div class="layout"><section class="stage">
  <div class="sectionhead"><div class="row"><h1>学新词</h1><span class="subtle">剩余 ${n} 词</span></div>${themeChoice()}</div>
  ${w?card(w):`<div class="box empty">${icon("cup",54)}<h2>本组已学完</h2><p>切换主题继续学习，或者回顾已经学过的词。</p><button class="solid" data-nav="review">复习已学词 ${icon('arrow')}</button></div>`}
  </section><aside class="rail">${daily()}${readInvite()}</aside></div>`;
}
function renderRound() {
 const r=ui.round, i=r.index, n=r.ids.length, complete=i>=n;
 return `<div class="layout"><section class="stage"><div class="sectionhead"><button class="return" data-end>${icon('back')} ${r.title}</button>
  <span class="subtle">${Math.min(n,i+1)} / ${n}</span></div>
  ${complete?`<div class="box empty final">${icon("cup",58)}<h1>本轮完成</h1>
  <p>练习了 ${n} 个单词，下一次学习时间已记录。</p>
  <div class="level">${scores.map((s,j)=>`<div><span>${s}</span><b>${r.scores.filter(x=>x===j).length}</b></div>`).join("")}</div>
  <button class="solid" data-end>返回${navs.find(row=>row[0]===ui.page)[2]} ${icon("arrow")}</button></div>`:
  card(activeWord(),r.cloze)}
  </section><aside class="rail">${daily()}
  <section class="box guide"><h2>练习提示</h2><p>${r.cloze?"先根据例句写出单词，再核对拼写。":"想一想这个词的含义和用法，再翻到背面。"}</p><p>根据实际回忆情况自评。提前复习不会推迟原有计划。</p></section>
  </aside></div>`;
}
function review() {
 const learned=Trail.learned(),due=Trail.learned(Date.now()),weak=Trail.weak(),records=Trail.book.records;
 const msg=due.length?"按到期时间排序，优先复习最早的词。":learned.length?"下次复习　"+dateText(records[learned[0]].due):"学完第一张卡，日程就会出现在这里。";
 return `<div class="pagehead"><h1>复习已学词</h1><span class="subtle">已学 ${learned.length} 词</span></div>
  <div class="layout revgrid">
  <section class="box revbox">
  <div class="intro"><div><span>到期复习</span><h2>${due.length} <small>词</small></h2></div>${icon("clock",62)}</div>
  <p>${msg}</p>
  ${learned.length?`<div class="seg"><button class="${ui.cloze?'on':''}" data-mode="cloze">${icon("pen",17)} 语境填空</button><button class="${!ui.cloze?'on':''}" data-mode="plain">${icon("cards",17)} 看词回忆</button></div>
  ${due.length?`<button class="solid" data-run="due">复习到期词 · ${due.length} ${icon("arrow")}</button>`:""}
  <button class="${due.length?"light":"solid"}" data-run="all">复习全部已学词 · ${learned.length} ${icon("arrow")}</button>
  ${weak.length?`<button class="light" data-run="weak">巩固易忘词 · ${weak.length} ${icon('arrow')}</button>`:""}
  <p class="note">提前练习不会推迟原有复习计划。</p>`:'<button class="solid" data-nav="learn">去学新词</button>'}
  </section>
  <section class="box schedule"><div class="row"><h2>复习日程</h2><span class="subtle">今天已复习 ${Trail.book.reviews[Trail.day(Date.now())]||0} 次</span></div>
    ${learned.length?learned.map(id=>`<button data-single="${id}" class="result"><span><b lang="en">${id}</b><small>练习 ${records[id].attempts} 次 · 忘记 ${records[id].lapses} 次</small></span>
      <span class="due">${dateText(records[id].due)} ${icon("right",15)}</span></button>`).join(""):`<div class="quiet">${icon("cards",44)}<p>完成自评后，忘记的词会在 10 分钟后<br>重新出现，记住的词会延长间隔。</p></div>`}
  </section></div>`;
}
function shelf() {
 return `<div class="pagehead"><h1>我的词库</h1><label class="search">${icon("search",19)}<input type="search" id="search" value="${esc(ui.search)}" placeholder="查找单词、释义或主题" aria-label="搜索词库"></label></div>
  <section class="box catalog"><div class="filters">${groups.map(([id,label])=>`<button data-filter="${id}" class="${ui.filter===id?'on':''}">${label}</button>`).join("")}<div id="shelfcount"></div></div><div id="list"></div></section>`;
}
function showList() {
 const ids=Trail.search(ui.filter,ui.search);
 $("#shelfcount").innerHTML=`<span>${ids.length} 词</span> ${ids.length?`<button class="light" data-run="shelf">练习当前列表 ${icon("arrow",16)}</button>`:""}`;
 $("#list").innerHTML=ids.length?ids.map(id=>{
   const w=Trail.wordMap.get(id),record=Trail.book.records[id];
   return `<div class="shelfrow"><button class="result" data-single="${id}"><span class="shelfword"><b lang="en">${id}</b><small>${w.pos} ${w.meaning}</small></span>
    <span class="shelftopic">${w.topic}</span><span class="shelfstat ${record?'studied':''}">${record?icon("check",15)+" 已学":"新词"}</span></button>
    ${starred(id)}${ui.filter==="clips"?`<button class="symbol" aria-label="移出摘词 ${id}" data-unclip="${id}">${icon("close",18)}</button>`:""}</div>`;
 }).join(""):`<div class="quiet">${icon("book",44)}<h2>${ui.search?"没有匹配词条":"这个分组还没有单词"}</h2><p>试试其他分组，或从英文阅读材料中摘词。</p><button class="light" data-nav="read">阅读摘词 ${icon("arrow",17)}</button></div>`;
}
function reading() {
 const old=Trail.book.cache;
 return `<div class="pagehead"><h1>阅读摘词</h1><span class="subtle">图片在本机识别</span></div>
  <div class="layout readgrid"><section class="box inputbox">
   <div class="row"><h2>导入英文段落</h2><button class="mini" data-clear>清空</button></div>
   <div class="inputs"><button class="light" data-photo>${icon("image",19)} 选照片</button><button class="light" data-camera>${icon("camera",19)} 拍照</button><button class="light" data-sample>${icon("scan",19)} 试读示例图片</button></div>
   <textarea id="passage" aria-label="英文阅读材料" spellcheck="false" maxlength="6000" placeholder="在这里粘贴英文，或在图片识别后核对文字…">${esc(ui.passage)}</textarea>
   <div class="row"><button class="textlink" data-text>使用示例原文</button><span class="subtle" id="chars">${ui.passage.length} / 6000</span></div>
   <button class="solid" data-extract ${ui.passage.trim()?'':'disabled'}>${icon("scan")} 提取词卡</button>
   <details id="online" ${ui.online?'open':''}><summary>${icon('cloud')} 课堂阅读材料 ${icon("down",16)}</summary>
    <p>启动随包的本机服务，或填写支持跨域读取的 HTTPS 地址。</p>
    <input id="source" type="url" value="${esc(ui.address)}" aria-label="阅读材料地址"><button class="light" data-fetch>获取阅读材料</button>
    ${old?`<button class="textlink" data-cache>读取缓存 · ${esc(old.title)}</button>`:''}
   </details>
  </section>
  <section id="matches" class="box hits"></section></div>`;
}
function showHits() {
 if(ui.page!=="read"||ui.round)return;
 const count=ui.picks.size;
 $("#matches").innerHTML=`<div class="row"><h2>匹配词条</h2><button class="mini" data-select ${ui.hits.length?'':'hidden'}>${count===ui.hits.length?'全不选':'全选'}</button></div>
   <p class="notice" role="status" id="msg">${esc(ui.readMsg||"共 120 个词条，常见词形自动归并。")}</p>
   ${ui.hits.length?`<div class="picklist">${ui.hits.map(id=>{
      const picked=ui.picks.has(id);
      return `<button class="result pick" role="checkbox" aria-checked="${picked}" data-pick="${id}"><i>${picked?icon('check',15):""}</i>
        <span><b lang="en">${id}</b><small>${Trail.wordMap.get(id).meaning}</small></span><span class="type">${Trail.book.records[id]?"已学":Trail.book.clips.includes(id)?"已摘":"新词"}</span></button>`;
    }).join("")}</div>
    <button class="solid" data-collect ${count?'':'disabled'}>加入摘词并学习 · ${count} ${icon("arrow",17)}</button>`:
    `<div class="quiet">${icon("scan",54)}<h2>校对原文，选择要学的词</h2><p>从一段英文开始，勾选后即可练习。<br>摘词只保存词条，不保存导入的照片。</p></div>`}
    `;
}
function draw(reset=true) {
 const oldScroll=window.scrollY;
 $("#nav").innerHTML=navs.map(([name,key,text])=>`<button data-nav="${name}" ${ui.page===name?'aria-current="page"':''}>${icon(key,19)}${text}${name==="review"&&Trail.learned(Date.now()).length?'<i></i>':''}</button>`).join("");
 $("#warning").hidden=!Trail.warning;
 $("#warning").textContent=Trail.warning;
 $("#app").innerHTML=ui.round?renderRound():({learn,review,read:reading,shelf})[ui.page]();
 if(!ui.round&&ui.page==="shelf")showList();
 if(!ui.round&&ui.page==="read")showHits();
 window.scrollTo(0,reset?0:oldScroll);
}
