const fs=require("fs"),vm=require("vm");const h=fs.readFileSync(require("path").join(__dirname,"iRacing-Lap-Coach.html"),"utf8");
const core=/<script id="core">([\s\S]*?)<\/script>/.exec(h)[1].replace('"use strict";','');vm.runInThisContext(core+";Object.assign(globalThis,{DS,EXAMPLE})");
const go=async(plan)=>{const r=await readIbt(exampleIbt(plan));const laps=findLaps(r,{name:"x"});const u=usable(laps);const best=u.laps.reduce((a,b)=>b.time<a.time?b:a);return{r,laps,u,best,secs:findCorners(best,u.laps)}};
const show=(g,pick)=>{const c=compare(g.u.laps,pick,null,g.secs);for(const x of c)console.log(" C"+x.s.n,"s",x.s.s*2,"lo",x.s.lo*2,"e",x.s.e*2,"loss",x.loss.toFixed(3),x.tips.map(t=>t.f(v=>(v*3.6).toFixed(1))).join(" | "));return c};
(async()=>{let g=await go(EXAMPLE);console.log(g.r.track,g.r.car,g.r.len.toFixed(0),g.laps.map(l=>l.time.toFixed(3)+l.why));show(g,null);console.log("limit",carLimit(g.u.laps,g.secs),"ideal",g.secs.reduce((t,s)=>t+Math.min(...g.u.laps.map(l=>sec(l,s))),0));
for(const f of [{early:25},{late:35},{slow:.06},{wide:2}])for(const c of[0,2]){g=await go([[],[],[{corner:c,...f}],[]]);console.log("fault",c,f);const x=compare(g.u.laps,g.laps[1],null,g.secs);x.filter(y=>y.loss>.02||y.tips.length).forEach(y=>console.log("   C"+y.s.n,y.loss.toFixed(3),y.tips.map(t=>t.f(v=>(v*3.6).toFixed(1))).join(" | ")));}
// every lap slow in different corners: how near does the estimate get to a perfect lap of this same made-up car?
const perfect=(await go([[],[],[]])).best.time;const sl=[0,1,2,3,4,5];for(const mk of [q=>sl.filter(c=>c!=q%2).map(c=>({corner:c,slow:.05})),q=>sl.slice(2).map(c=>({corner:c,early:20,late:20}))]){g=await go([0,1,2,3,4].map(mk));console.log("perfect",perfect.toFixed(2),"best",g.best.time.toFixed(2),"estimate",carLimit(g.u.laps,g.secs)?.toFixed(2))}
// cut off, junk
const b=exampleIbt([[],[],[]]);console.log("cut",findLaps(await readIbt(b.slice(0,b.size*.7)),{}).length);
for(const j of [b.slice(0,50),new Blob([new Uint8Array(5000)])])await readIbt(j).then(()=>console.log("BAD"),e=>console.log("ok:",e.message));
})()
