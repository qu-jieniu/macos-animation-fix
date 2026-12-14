(()=>{const T=[];let ev=[];const t0=performance.timeOrigin;
function f(ts){T.push(t0+ts);requestAnimationFrame(f)}requestAnimationFrame(f);
addEventListener('resize',()=>ev.push(['resize',t0+performance.now()]));
document.addEventListener('visibilitychange',()=>ev.push([document.visibilityState,t0+performance.now()]));
setInterval(()=>{if(!T.length&&!ev.length)return;navigator.sendBeacon('/log',JSON.stringify({page:document.title,frames:T.splice(0),ev:ev.splice(0)}))},500);})();
