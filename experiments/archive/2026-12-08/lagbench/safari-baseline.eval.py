import json, subprocess, time, statistics, pathlib
LB = pathlib.Path("/tmp/lagbench")
# open fresh bench window served over http
r = subprocess.run(["osascript","-e",'''tell application "Safari"
  make new document with properties {URL:"http://127.0.0.1:8765/a.html"}
  delay 1.5
  set w to front window
  tell w to make new tab with properties {URL:"http://127.0.0.1:8765/b.html"}
  delay 1.5
  set current tab of w to tab 1 of w
  return id of w
end tell'''],capture_output=True,text=True)
WID = int(r.stdout.strip()); print("wid", WID, r.stderr)

JXA = r'''
function run(argv){
 const [wid,n,x0,y0,x1,y1,x2,y2] = argv.map(Number);
 const S = Application('Safari'); const w = S.windows.byId(wid); const out=[];
 const delay = s => { const t=Date.now(); while(Date.now()-t<s*1000){} };
 for (let i=0;i<n;i++){ const big=i%2==0; out.push(['resize',Date.now()]);
   w.bounds = big? {x:x0,y:y0,width:x1-x0,height:y1-y0} : {x:x0,y:y0,width:x2-x0,height:y2-y0}; delay(0.25);}
 for (let i=0;i<n;i++){ const ti = (i%2==0)?1:0; out.push(['tab',Date.now(), ti]);
   w.currentTab = w.tabs[ti]; delay(0.25);}
 return JSON.stringify(out);
}'''
(LB/"drive.js").write_text(JXA)

def bench(label, geom, n=16):
    ev = LB/"events.jsonl"; ev.write_text("")
    time.sleep(0.6)
    out = subprocess.run(["osascript","-l","JavaScript",str(LB/"drive.js"),str(WID),str(n),*map(str,geom)],capture_output=True,text=True)
    time.sleep(1.2)
    cmds = json.loads(out.stdout) if out.stdout.strip() else []
    if not cmds: print(out.stderr); return
    frames = {}; 
    for line in ev.read_text().splitlines():
        d=json.loads(line); frames.setdefault(d['page'],[]).extend(d['frames'])
    for k in frames: frames[k].sort()
    allf = sorted(f for v in frames.values() for f in v)
    tab_lat=[]; rs_gap=[]; rs_lat=[]
    for c in cmds:
        if c[0]=='tab':
            tgt = 'bench-b' if c[2]==1 else 'bench-a'
            nxt=[f for f in frames.get(tgt,[]) if f>c[1]]
            if nxt: tab_lat.append(nxt[0]-c[1])
        else:
            win=[f for f in allf if c[1]<=f<=c[1]+250]
            if len(win)>1: rs_gap.append(max(b-a for a,b in zip(win,win[1:])))
            nxt=[f for f in allf if f>c[1]]
            if nxt: rs_lat.append(nxt[0]-c[1])
    med=lambda x: statistics.median(x) if x else float('nan')
    p90=lambda x: sorted(x)[int(len(x)*0.9)] if x else float('nan')
    res=dict(label=label, tab_med=round(med(tab_lat),1), tab_p90=round(p90(tab_lat),1),
             resize_gap_med=round(med(rs_gap),1), resize_gap_p90=round(p90(rs_gap),1), resize_firstframe_med=round(med(rs_lat),1))
    print(res); return res

PORTRAIT=(-1060,0,-60,1500,-360,1100)
results=[]
results.append(bench("portrait-270 #1",PORTRAIT))
results.append(bench("portrait-270 #2",PORTRAIT))