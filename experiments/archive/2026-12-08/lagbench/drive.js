
function run(argv){
 const [wid,n,x0,y0,x1,y1,x2,y2] = argv.map(Number);
 const S = Application('Safari'); const w = S.windows.byId(wid); const out=[];
 const delay = s => { const t=Date.now(); while(Date.now()-t<s*1000){} };
 for (let i=0;i<n;i++){ const big=i%2==0; out.push(['resize',Date.now()]);
   w.bounds = big? {x:x0,y:y0,width:x1-x0,height:y1-y0} : {x:x0,y:y0,width:x2-x0,height:y2-y0}; delay(0.25);}
 for (let i=0;i<n;i++){ const ti = (i%2==0)?1:0; out.push(['tab',Date.now(), ti]);
   w.currentTab = w.tabs[ti]; delay(0.25);}
 return JSON.stringify(out);
}