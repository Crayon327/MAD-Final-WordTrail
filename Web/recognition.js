/* Offline photo recognition. The English model and the worker are bundled
   locally so the browser never posts images to a server. */
const PhotoReader = (() => {
  function bytes(value) {
    const source = atob(value);
    const target = new Uint8Array(source.length);
    for (let i=0; i<source.length; i++) target[i] = source.charCodeAt(i);
    return target;
  }
  function library() {
    if (window.WORDTRAIL_OCR && window.Tesseract) return Promise.resolve();
    return new Promise((resolve,reject) => {
      const script=document.createElement("script");
      script.onload=resolve;
      script.onerror=()=>reject(new Error("未找到离线组件，请完整解压后再打开。"));
      script.src="./Web/offline-ocr.js";
      document.head.appendChild(script);
    });
  }
  async function decode(file) {
    if (!file || file.size > 18 * 1024 * 1024) throw new Error("请选择一张 18 MB 以内的英文图片。");
    let image;
    try { image=await createImageBitmap(file); }
    catch { throw new Error("无法读取这张图片，请尝试清晰的 JPG 或 PNG。"); }
    const ratio=Math.min(2,2150/Math.max(image.width,image.height));
    const canvas=document.createElement("canvas");
    canvas.width=Math.max(1,Math.round(image.width*ratio));
    canvas.height=Math.max(1,Math.round(image.height*ratio));
    const ctx=canvas.getContext("2d");
    ctx.fillStyle="white";
    ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.drawImage(image,0,0,canvas.width,canvas.height);
    image.close();
    return canvas;
  }
  async function recognize(file,progress) {
    const image=await decode(file);
    await library();
    const parts=window.WORDTRAIL_OCR;
    const scriptURL=items=>URL.createObjectURL(new Blob(items,{type:"application/javascript"}));
    const bootstrap='const actualFetch=self.fetch.bind(self);self.fetch=(url,options)=>{'+
      'if(String(url).endsWith("/eng.traineddata.gz")){const s=atob("'+parts.eng+'");'+
      'const data=new Uint8Array(s.length);for(let i=0;i<s.length;i++)data[i]=s.charCodeAt(i);'+
      'return Promise.resolve(new Response(data,{status:200}));}'+
      'if(String(url).startsWith("blob:"))return actualFetch(url,options);'+
      'return Promise.reject(new Error("Only bundled resources are available."));};\n';
    const workerURL=scriptURL([bootstrap,bytes(parts.core),"\n;",bytes(parts.worker)]);
    let worker, timeout, ended=false;
    const timedOut = new Promise((_,reject) => {
      timeout=setTimeout(()=>reject(new Error("识别超时，请缩小图片重试。")),45000);
    });
    const run=async()=>{
      worker=await Tesseract.createWorker("eng",1,{
        workerPath:workerURL,workerBlobURL:false,corePath:workerURL+"#bundled.js",
        langPath:workerURL,cacheMethod:"none",errorHandler:()=>{},
        logger:event=>{ if(!ended && event.status==="recognizing text") progress(Math.round(event.progress*100)); }
      });
      if(ended){await worker.terminate();return "";}
      const result=await worker.recognize(image);
      return result.data.text.trim().slice(0,6000);
    };
    try {return await Promise.race([run(),timedOut]);}
    finally {
      ended=true; clearTimeout(timeout);
      if(worker) await worker.terminate();
      URL.revokeObjectURL(workerURL);
    }
  }
  return {recognize,bytes};
})();
