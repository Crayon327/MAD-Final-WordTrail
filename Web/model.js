"use strict";
const Trail = (() => {
  const words = JSON.parse(document.getElementById("wordbank").textContent);
  const wordMap = new Map(words.map(w=>[w.term,w]));
  const forms = new Map(words.flatMap(w=>[w.term,...w.forms].map(f=>[f,w.term])));
  const topics = [...new Set(words.map(w=>w.topic))];
  const key = "wordtrail.ielts.v1", goals=[5,8,12,20], delays=[0,1,3,7,14,30];
  const freshBook = () => ({schema:1,goal:8,topic:"",records:{},stars:[],clips:[],reviews:{},cache:null});
  const day = now => { const t=new Date(now); return [t.getFullYear(),t.getMonth()+1,t.getDate()].join("-"); };
  function matches(text) {
    const tokens = text.slice(0,6000).toLowerCase().match(/[\p{L}\p{N}]+/gu)||[];
    return [...new Set(tokens.map(x=>forms.get(x)).filter(Boolean))];
  }
  function packet(value) {
    return !!value && typeof value.title==="string" && typeof value.text==="string"
      && value.title.trim().length && value.title.length<=72 && !/[\r\n\0]/.test(value.title)
      && value.text.trim().length>=20 && value.text.length<=6000 && !value.text.includes("\0")
      && matches(value.text).length>0;
  }
  function valid(book) {
    const names = a=>Array.isArray(a)&&new Set(a).size===a.length&&a.every(k=>wordMap.has(k));
    const count = n=>Number.isInteger(n)&&n>=0&&n<=10000000;
    const object = x=>!!x&&typeof x==="object"&&!Array.isArray(x);
    return object(book)&&book.schema===1 && goals.includes(book.goal) && (book.topic===""||topics.includes(book.topic))
      && names(book.clips) && names(book.stars) && (book.cache===null||packet(book.cache))
      && object(book.reviews) && Object.values(book.reviews).every(count)
      && object(book.records) && Object.entries(book.records).every(([id,r])=>
        wordMap.has(id)&&object(r)&&Number.isInteger(r.stage)&&r.stage>=0&&r.stage<=5&&
        [r.first,r.last,r.due].every(n=>Number.isSafeInteger(n)&&n>=0&&n<8640000000000000)
        && r.first<=r.last && r.last<r.due && r.due-r.last<=32*86400000
        && count(r.attempts)&&r.attempts>0&&count(r.lapses)&&r.lapses<=r.attempts&&[0,1,2].includes(r.rating));
  }
  let book=freshBook(), warning="", locked=false, temporary=false;
  let lastVersion=null;
  try {
    lastVersion=localStorage.getItem(key);
    if(lastVersion!==null) {
      const candidate=JSON.parse(lastVersion);
      if(!valid(candidate)) throw new SyntaxError();
      book=candidate;
    }
  } catch(e) {
    if(e instanceof SyntaxError) {
      warning="原记录无法读取，已保留文件。本次仅临时练习。"; locked=true;
    } else {
      warning="本浏览器未开放本地存储，关闭后本次练习会清空。";temporary=true;
    }
  }
  function save(mutate) {
    const next=JSON.parse(JSON.stringify(book));
    mutate(next);
    if(!valid(next)) throw new Error("操作未保存，进度保持不变。");
    if(!temporary&&!locked) {
      try {
        if(localStorage.getItem(key)!==lastVersion) throw new Error("conflict");
        const contents=JSON.stringify(next);
        localStorage.setItem(key,contents);
        lastVersion=contents;
      } catch(e) {
        throw new Error(e.message==="conflict"?"另一窗口已更新记录，请刷新后继续。":"本地存储失败，请检查可用空间。");
      }
    }
    book=next;
  }
  function schedule(prev,rating,now=Date.now()) {
    let stage=[0,1,Math.min(5,Math.max(2,(prev?.stage||0)+1))][rating];
    const date=new Date(now);
    let due=stage===0 ? now+600000 : date.setDate(date.getDate()+delays[stage]);
    if(prev&&prev.due>now&&prev.due<=due){due=prev.due;stage=Math.min(stage,prev.stage);}
    return {first:Math.min(prev?.first??now,now),last:now,due,stage,
      attempts:(prev?.attempts||0)+1,lapses:(prev?.lapses||0)+(rating===0?1:0),rating};
  }
  function grade(term,rating,now=Date.now()) {
    save(b=>{
      const prev=b.records[term];
      if(prev) b.reviews[day(now)]=(b.reviews[day(now)]||0)+1;
      b.records[term]=schedule(prev,rating,now);
    });
    return book.records[term];
  }
  const fresh = ()=>words.filter(w=>!book.records[w.term]&&(!book.topic||w.topic===book.topic));
  const learned = (until=Infinity)=>Object.keys(book.records)
    .filter(k=>book.records[k].due<=until)
    .sort((a,b)=>book.records[a].due-book.records[b].due||a.localeCompare(b));
  const today=(now=Date.now())=>Object.values(book.records).filter(r=>day(r.first)===day(now)).length;
  const weak=()=>learned().filter(id=>book.records[id].rating!==2||book.records[id].stage===0);
  const onShelf=filter=>({all:words.map(w=>w.term),learned:learned(),stars:book.stars,clips:book.clips,weak:weak()})[filter]||[];
  function search(filter,q) {
    const query=q.trim().toLowerCase();
    return onShelf(filter).filter(id=>{
      const w=wordMap.get(id);
      return !query||[id,w.meaning,w.topic,w.phrase].some(x=>x.toLowerCase().includes(query))||w.forms.includes(query);
    });
  }
  function toggleStar(id) {
    save(b=>{b.stars=b.stars.includes(id)?b.stars.filter(x=>x!==id):[id,...b.stars];});
  }
  function collect(ids) {
    const added=ids.filter(id=>!book.clips.includes(id));
    save(b=>{b.clips=[...new Set([...added,...b.clips])];});
    return new Set(added).size;
  }
  return {words,wordMap,forms,topics,goals,delays,day,save,schedule,grade,today,learned,weak,fresh,search,matches,
    packet,valid,collect,toggleStar,get book(){return book;},get warning(){return warning;}};
})();
