part of 'html_renderer.dart';

const reportCss = r'''
:root{
  --bg:#060a14;
  --bg-2:#0c1324;
  --surface:rgba(15,23,42,.80);
  --surface-solid:#0f172a;
  --surface-2:#131e36;
  --surface-hover:rgba(30,41,59,.92);
  --border:rgba(148,163,184,.16);
  --border-strong:rgba(45,212,191,.36);
  --ink:#f1f5f9;
  --ink-2:#cbd5e1;
  --muted:#94a3b8;
  --accent:#2dd4bf;
  --accent-2:#38bdf8;
  --accent-3:#818cf8;
  --accent-soft:rgba(45,212,191,.13);
  --crit:#f43f5e;
  --high:#fb923c;
  --med:#facc15;
  --low:#38bdf8;
  --info:#2dd4bf;
  --ok:#34d399;
  --shadow:0 14px 36px rgba(2,6,23,.46);
  --radius:14px;
  --mono:ui-monospace,"SFMono-Regular",Menlo,Monaco,Consolas,"Liberation Mono",monospace;
  --sans:Inter,-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;
}
[data-theme="light"]{
  --bg:#f2f6fb;
  --bg-2:#e7eef7;
  --surface:rgba(255,255,255,.90);
  --surface-solid:#ffffff;
  --surface-2:#f8fafc;
  --surface-hover:#f1f5f9;
  --border:rgba(15,23,42,.10);
  --border-strong:rgba(13,148,136,.36);
  --ink:#0f172a;
  --ink-2:#334155;
  --muted:#64748b;
  --accent:#0d9488;
  --accent-2:#0284c7;
  --accent-3:#4f46e5;
  --accent-soft:rgba(13,148,136,.10);
  --crit:#e11d48;
  --high:#ea580c;
  --med:#ca8a04;
  --low:#0284c7;
  --info:#0d9488;
  --ok:#059669;
  --shadow:0 10px 26px rgba(15,23,42,.07);
}
*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{
  margin:0;
  font-family:var(--sans);
  color:var(--ink);
  background:var(--bg);
  line-height:1.5;
  overflow-x:hidden;
  min-height:100vh;
}
body::before{
  content:"";
  position:fixed;
  inset:0;
  z-index:-2;
  background:
    radial-gradient(840px 460px at 6% -6%,rgba(45,212,191,.16),transparent 62%),
    radial-gradient(720px 440px at 94% 4%,rgba(56,189,248,.14),transparent 60%),
    radial-gradient(620px 480px at 50% 102%,rgba(129,140,248,.13),transparent 62%);
  pointer-events:none;
  animation:auroraShift 18s ease-in-out infinite alternate;
}
[data-theme="light"] body::before{opacity:.48}
@keyframes auroraShift{
  0%{transform:translate3d(0,0,0) scale(1)}
  50%{transform:translate3d(-1.5%,1%,0) scale(1.04)}
  100%{transform:translate3d(1.5%,-1%,0) scale(1.02)}
}
@keyframes pulseDot{
  0%,100%{transform:scale(1);opacity:1;box-shadow:0 0 0 0 rgba(45,212,191,.65)}
  50%{transform:scale(1.18);opacity:.88;box-shadow:0 0 0 7px rgba(45,212,191,0)}
}
@keyframes edgeFlow{to{stroke-dashoffset:-24}}
@keyframes barGrow{from{transform:scaleX(0)}to{transform:scaleX(1)}}
@keyframes radarPop{
  0%{opacity:0;transform:scale(.22)}
  100%{opacity:1;transform:scale(1)}
}
@keyframes cardEnter{
  from{opacity:0;transform:translateY(12px) scale(.99)}
  to{opacity:1;transform:translateY(0) scale(1)}
}
@keyframes pulseRing{
  0%{box-shadow:0 0 0 0 rgba(45,212,191,.5)}
  100%{box-shadow:0 0 0 14px rgba(45,212,191,0)}
}
#scroll-progress{
  position:fixed;top:0;left:0;height:3px;width:0%;z-index:120;
  background:linear-gradient(90deg,var(--accent),var(--accent-2),var(--accent-3));
  box-shadow:0 0 12px rgba(45,212,191,.7);
  transition:width .08s linear;
}
.skip{position:absolute;left:-999px}
.skip:focus{
  left:14px;top:14px;z-index:200;
  background:var(--surface-solid);color:var(--ink);
  padding:8px 12px;border-radius:10px;border:1px solid var(--accent);
}
header.topbar{
  position:sticky;top:0;z-index:60;
  background:rgba(6,10,20,.82);
  backdrop-filter:blur(18px);-webkit-backdrop-filter:blur(18px);
  border-bottom:1px solid var(--border);
}
[data-theme="light"] header.topbar{background:rgba(255,255,255,.88)}
.topbar-row{
  display:flex;justify-content:space-between;align-items:center;gap:14px;
  max-width:1480px;margin:0 auto;padding:10px 22px;
}
.brand{display:flex;align-items:center;gap:10px}
.brand-logo{
  font-size:22px;font-weight:800;letter-spacing:-.04em;
  background:linear-gradient(120deg,var(--accent),var(--accent-2),var(--accent-3));
  -webkit-background-clip:text;background-clip:text;color:transparent;
}
.brand-pill{
  display:inline-flex;align-items:center;gap:6px;
  font:700 10px var(--mono);letter-spacing:.08em;text-transform:uppercase;
  color:var(--accent);background:var(--accent-soft);
  border:1px solid rgba(45,212,191,.3);padding:3px 9px;border-radius:999px;
}
.pulse-dot{width:6px;height:6px;border-radius:50%;background:var(--accent);animation:pulseDot 2.2s ease-in-out infinite}
.topbar-right{display:flex;align-items:center;gap:8px;flex-wrap:wrap;justify-content:flex-end}
.header-meta{text-align:right;font-size:12px;font-weight:700}
.header-meta small{display:block;font:500 10px var(--mono);color:var(--muted)}
.btn-ghost{
  display:inline-flex;align-items:center;gap:6px;
  background:var(--surface);color:var(--ink);
  border:1px solid var(--border);border-radius:9px;
  padding:6px 11px;font:600 11.5px var(--sans);cursor:pointer;
  transition:transform .15s ease,border-color .15s ease,background .15s ease;
}
.btn-ghost:hover{transform:translateY(-1px);border-color:var(--accent);background:var(--surface-hover)}
.tabbar-wrap{
  border-top:1px solid var(--border);
  background:rgba(11,18,34,.55);
}
[data-theme="light"] .tabbar-wrap{background:rgba(241,245,249,.75)}
.tabbar{
  display:flex;align-items:center;gap:6px;overflow-x:auto;
  max-width:1480px;margin:0 auto;padding:8px 22px;
  scrollbar-width:none;
}
.tabbar::-webkit-scrollbar{display:none}
.tab-btn{
  display:inline-flex;align-items:center;gap:7px;
  padding:7px 13px;border-radius:10px;white-space:nowrap;
  background:transparent;color:var(--ink-2);
  border:1px solid transparent;font:600 12.5px var(--sans);cursor:pointer;
  transition:all .18s cubic-bezier(.22,1,.36,1);
}
.tab-btn:hover{background:var(--surface-hover);color:var(--ink)}
.tab-btn.active{
  background:linear-gradient(120deg,rgba(45,212,191,.18),rgba(56,189,248,.16));
  color:var(--accent);
  border-color:rgba(45,212,191,.42);
  box-shadow:0 4px 14px rgba(45,212,191,.14);
}
.tab-count{
  font:700 10px var(--mono);padding:1px 6px;border-radius:999px;
  background:var(--surface-solid);border:1px solid var(--border);color:var(--muted);
}
.tab-btn.active .tab-count{color:var(--accent);border-color:rgba(45,212,191,.4)}
.layout{
  display:grid;
  grid-template-columns:236px minmax(0,1fr);
  max-width:1480px;margin:0 auto;
}
aside.sidebar{
  position:sticky;top:102px;height:calc(100vh - 102px);overflow-y:auto;
  padding:14px 10px 24px;border-right:1px solid var(--border);
  background:rgba(11,18,34,.44);backdrop-filter:blur(10px);
}
[data-theme="light"] aside.sidebar{background:rgba(255,255,255,.55)}
aside.sidebar::-webkit-scrollbar{width:5px}
aside.sidebar::-webkit-scrollbar-thumb{background:var(--border);border-radius:999px}
.nav-label{
  font:700 9.5px var(--mono);letter-spacing:.14em;color:var(--muted);
  text-transform:uppercase;margin:2px 6px 8px;
}
#nav-search{
  width:100%;margin:0 0 10px;padding:7px 9px;font-size:12px;
  border-radius:9px;border:1px solid var(--border);
  background:var(--surface-solid);color:var(--ink);
}
aside nav a{
  display:flex;justify-content:space-between;align-items:center;gap:6px;
  padding:6px 9px;margin-bottom:2px;border-radius:8px;
  color:var(--ink-2);text-decoration:none;font-size:12px;font-weight:500;
  border-left:2px solid transparent;transition:all .14s ease;
}
aside nav a:hover{background:var(--surface-hover);color:var(--ink);transform:translateX(2px)}
aside nav a.active{
  background:linear-gradient(90deg,var(--accent-soft),transparent);
  color:var(--accent);font-weight:600;border-left-color:var(--accent);
}
.nav-badge{
  font:700 9.5px var(--mono);padding:1px 6px;border-radius:999px;
  background:var(--surface-solid);border:1px solid var(--border);color:var(--muted);
}
main{padding:18px 24px 64px;min-width:0}
section{
  background:var(--surface);backdrop-filter:blur(14px);-webkit-backdrop-filter:blur(14px);
  border:1px solid var(--border);border-radius:var(--radius);
  padding:20px 22px;margin-bottom:16px;box-shadow:var(--shadow);
  scroll-margin-top:114px;
  animation:cardEnter .36s cubic-bezier(.22,1,.36,1) both;
}
section.tab-hidden{display:none!important}
section.flash-highlight{animation:pulseRing .9s ease-out}
.sec-head{display:flex;justify-content:space-between;align-items:baseline;gap:12px;flex-wrap:wrap;margin-bottom:10px}
.eyebrow{font:700 10px var(--mono);letter-spacing:.14em;color:var(--accent);text-transform:uppercase}
h1{
  margin:2px 0 6px;font-size:clamp(22px,2.8vw,32px);line-height:1.12;letter-spacing:-.03em;
  background:linear-gradient(125deg,var(--ink) 35%,var(--accent-2));
  -webkit-background-clip:text;background-clip:text;color:transparent;
}
h2{margin:2px 0 4px;font-size:19px;letter-spacing:-.02em}
h3{margin:14px 0 8px;font-size:14px;letter-spacing:-.01em;color:var(--ink)}
.muted{color:var(--muted);font-size:12.5px}
.hero-banner{
  display:flex;justify-content:space-between;align-items:center;gap:18px;flex-wrap:wrap;
  padding:18px 20px;margin:0 0 14px;border-radius:14px;
  background:linear-gradient(135deg,rgba(15,23,42,.95),rgba(13,148,136,.16) 58%,rgba(56,189,248,.14));
  border:1px solid var(--border-strong);
}
[data-theme="light"] .hero-banner{
  background:linear-gradient(135deg,#ffffff,rgba(13,148,136,.08) 58%,rgba(2,132,199,.08));
}
.hero-meta-row{display:flex;flex-wrap:wrap;gap:6px;margin:6px 0}
.chip{
  display:inline-flex;align-items:center;gap:5px;
  font:600 10.5px var(--mono);padding:3px 8px;border-radius:999px;
  background:var(--surface-solid);border:1px solid var(--border);color:var(--ink-2);
}
.chip.accent{color:var(--accent);border-color:rgba(45,212,191,.38);background:var(--accent-soft)}
.notice{
  padding:10px 13px;border-radius:10px;background:var(--accent-soft);
  border:1px solid rgba(45,212,191,.26);border-left:3px solid var(--accent);
  color:var(--ink-2);font-size:12px;margin:10px 0;
}
.gauge-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(210px,1fr));gap:10px;margin:12px 0}
.gauge-card{
  display:flex;align-items:center;gap:13px;padding:12px 14px;border-radius:12px;
  background:var(--surface-solid);border:1px solid var(--border);
  transition:transform .18s ease,border-color .18s ease,box-shadow .18s ease;
}
.gauge-card:hover{transform:translateY(-2px);border-color:var(--border-strong);box-shadow:0 10px 24px rgba(45,212,191,.12)}
.ring-wrap{position:relative;width:64px;height:64px;flex-shrink:0}
.ring-wrap svg{width:64px;height:64px;transform:rotate(-90deg)}
.ring-bg{fill:none;stroke:var(--border);stroke-width:6.5}
.ring-fg{
  fill:none;stroke-width:6.5;stroke-linecap:round;
  stroke-dasharray:163.4;stroke-dashoffset:163.4;
  transition:stroke-dashoffset 1.15s cubic-bezier(.22,1,.36,1);
}
.ring-val{
  position:absolute;inset:0;display:flex;align-items:center;justify-content:center;
  font:800 13.5px var(--mono);color:var(--ink);
}
.gauge-info span{display:block;font-size:11.5px;font-weight:700;text-transform:uppercase;letter-spacing:.04em}
.gauge-info small{display:block;font-size:11px;color:var(--muted);margin-top:2px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(135px,1fr));gap:10px;margin:12px 0}
.metric{
  position:relative;overflow:hidden;padding:11px 13px;border-radius:12px;
  background:var(--surface-solid);border:1px solid var(--border);
  transition:transform .16s ease,border-color .16s ease;
}
.metric:hover{transform:translateY(-2px);border-color:var(--border-strong)}
.metric::before{
  content:"";position:absolute;top:0;left:0;right:0;height:2px;
  background:linear-gradient(90deg,var(--accent),var(--accent-2));opacity:.75;
}
.metric span{display:block;font-size:10px;font-weight:700;letter-spacing:.05em;text-transform:uppercase;color:var(--muted)}
.metric strong{display:block;font:800 22px var(--mono);color:var(--ink);margin:3px 0 1px;letter-spacing:-.02em}
.metric small{display:block;font-size:10.5px;color:var(--muted)}
.bento-2{display:grid;grid-template-columns:repeat(auto-fit,minmax(310px,1fr));gap:12px;margin:12px 0}
.bento-3{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px;margin:12px 0}
.panel{
  background:var(--surface-solid);border:1px solid var(--border);
  border-radius:12px;padding:14px 16px;
  transition:border-color .18s ease;
}
.panel:hover{border-color:rgba(148,163,184,.28)}
.panel h3{margin:0 0 10px;font-size:13px;text-transform:uppercase;letter-spacing:.05em;color:var(--ink-2)}
.donut-layout{display:flex;align-items:center;gap:16px;flex-wrap:wrap}
.donut-box{position:relative;width:138px;height:138px;flex-shrink:0}
.donut-box svg{width:138px;height:138px;transform:rotate(-90deg)}
.donut-seg{transition:stroke-width .2s ease,opacity .2s ease;cursor:pointer}
.donut-seg:hover{stroke-width:21;opacity:1}
.donut-center{
  position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;
  pointer-events:none;text-align:center;
}
.donut-center b{font:800 22px var(--mono);color:var(--ink);line-height:1}
.donut-center small{font-size:10px;color:var(--muted);margin-top:3px;text-transform:uppercase;letter-spacing:.06em}
.donut-legend{flex:1;min-width:125px;display:grid;gap:5px}
.legend-row{
  display:flex;align-items:center;justify-content:space-between;font-size:11.5px;
  padding:4px 8px;border-radius:7px;background:rgba(148,163,184,.06);
  cursor:pointer;transition:background .15s ease;
}
.legend-row:hover{background:var(--accent-soft)}
.legend-left{display:flex;align-items:center;gap:7px;font-weight:600;text-transform:capitalize}
.legend-dot{width:8px;height:8px;border-radius:50%}
.radar-wrap{display:flex;flex-direction:column;align-items:center}
.radar-wrap svg{width:100%;max-width:270px;height:auto}
.radar-poly{
  transform-origin:135px 125px;
  animation:radarPop .95s cubic-bezier(.22,1,.36,1) both;
}
.radar-dot{cursor:pointer;transition:r .16s ease}
.radar-dot:hover{r:6.5}
.radar-readout{
  margin-top:6px;padding:6px 10px;border-radius:8px;width:100%;text-align:center;
  font:600 11px var(--mono);color:var(--accent);background:var(--accent-soft);
  border:1px solid rgba(45,212,191,.24);
}
.bars{display:grid;gap:8px}
.bar-row{display:grid;grid-template-columns:120px 1fr 38px;gap:8px;align-items:center;font-size:11.5px}
.bar-row.clickable{cursor:pointer;padding:2px 4px;border-radius:6px;transition:background .14s ease}
.bar-row.clickable:hover{background:var(--accent-soft)}
.bar-row span{color:var(--ink-2);font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.bar-row b{font:700 11.5px var(--mono);text-align:right;color:var(--ink)}
.track{height:8px;background:rgba(148,163,184,.14);border-radius:999px;overflow:hidden}
.track>div{
  height:100%;border-radius:999px;
  background:linear-gradient(90deg,var(--accent),var(--accent-2));
  transform-origin:left center;animation:barGrow .85s cubic-bezier(.22,1,.36,1) both;
}
.track>div.hot{background:linear-gradient(90deg,var(--high),var(--crit))}
.track>div.purple{background:linear-gradient(90deg,var(--accent-2),var(--accent-3))}
.spotlight-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:10px;margin:10px 0}
.spot-card{
  display:flex;flex-direction:column;justify-content:space-between;gap:8px;
  padding:13px 14px;border-radius:12px;background:var(--surface-2);
  border:1px solid var(--border);border-left:3px solid var(--accent);
  transition:transform .16s ease,border-color .16s ease;
}
.spot-card:hover{transform:translateY(-2px);border-color:var(--border-strong)}
.spot-card.sev-critical{border-left-color:var(--crit)}
.spot-card.sev-high{border-left-color:var(--high)}
.spot-card.sev-medium{border-left-color:var(--med)}
.spot-title{font-size:13px;font-weight:700;color:var(--ink);margin:0}
.spot-path{font:500 11px var(--mono);color:var(--muted);word-break:break-all}
.spot-desc{font-size:12px;color:var(--ink-2);margin:0}
.spot-btn{
  align-self:flex-start;padding:4px 9px;border-radius:7px;font:700 11px var(--mono);
  background:var(--accent-soft);color:var(--accent);border:1px solid rgba(45,212,191,.35);cursor:pointer;
}
.spot-btn:hover{background:var(--accent);color:#04121b}
.table-wrap{
  overflow-x:auto;border-radius:10px;border:1px solid var(--border);
  background:var(--surface-solid);margin:8px 0;
}
table{width:100%;border-collapse:collapse;font-size:12px}
th,td{padding:8px 10px;border-bottom:1px solid var(--border);text-align:left;vertical-align:top}
th{
  font:700 10px var(--mono);text-transform:uppercase;letter-spacing:.06em;
  color:var(--muted);background:rgba(148,163,184,.07);
}
tbody tr:hover{background:rgba(45,212,191,.06)}
tbody tr:last-child td{border-bottom:none}
.graph{border-radius:12px;background:var(--surface-solid);border:1px solid var(--border);padding:14px;margin:10px 0}
.graph svg{width:100%;height:auto;display:block}
.graph .edge-line{stroke-dasharray:6 6;animation:edgeFlow 1.8s linear infinite;transition:stroke .2s ease,opacity .2s ease,stroke-width .2s ease}
.graph .mod-node{cursor:pointer;transition:opacity .2s ease}
.graph.has-focus .mod-node{opacity:.26}
.graph.has-focus .mod-node.lit{opacity:1}
.graph.has-focus .edge-line{opacity:.10}
.graph.has-focus .edge-line.lit{opacity:1;stroke:var(--accent);stroke-width:2.4}
.graph-inspector{
  margin-top:8px;padding:7px 11px;border-radius:8px;
  font:600 11.5px var(--mono);color:var(--accent);
  background:var(--accent-soft);border:1px solid rgba(45,212,191,.28);
}
.filters{
  display:grid;grid-template-columns:repeat(auto-fit,minmax(135px,1fr));
  gap:8px;align-items:end;margin:10px 0;padding:12px;border-radius:12px;
  background:var(--surface-solid);border:1px solid var(--border);
}
label{display:block;font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:.05em;color:var(--muted)}
input,select,button{font:inherit}
input,select{
  width:100%;padding:7px 10px;margin-top:4px;border:1px solid var(--border);
  border-radius:8px;background:var(--bg-2);color:var(--ink);font-size:12.5px;
}
input:focus,select:focus{outline:none;border-color:var(--accent);box-shadow:0 0 0 3px rgba(45,212,191,.16)}
.quick-chips{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0;align-items:center}
.sev-chip{
  display:inline-flex;align-items:center;gap:5px;padding:5px 10px;border-radius:999px;
  font:700 11px var(--sans);cursor:pointer;background:var(--surface-solid);
  color:var(--ink-2);border:1px solid var(--border);transition:all .15s ease;
}
.sev-chip:hover{transform:translateY(-1px);border-color:var(--accent)}
.sev-chip.active{background:var(--accent-soft);color:var(--accent);border-color:var(--accent)}
.toolbar-row{display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px;margin:6px 0 10px}
button.btn-primary{
  padding:8px 12px;border-radius:9px;
  background:linear-gradient(120deg,var(--accent),var(--accent-2));
  color:#04121b;font-weight:700;font-size:12px;border:none;cursor:pointer;
}
.finding,.action{
  background:var(--surface-solid);border:1px solid var(--border);
  border-left:3.5px solid var(--accent);border-radius:12px;
  padding:12px 15px;margin:9px 0;
  transition:transform .16s ease,box-shadow .16s ease;
}
.finding:hover,.action:hover{transform:translateY(-1px);box-shadow:0 10px 22px rgba(2,6,23,.22)}
.finding[data-severity="critical"]{border-left-color:var(--crit)}
.finding[data-severity="high"]{border-left-color:var(--high)}
.finding[data-severity="medium"]{border-left-color:var(--med)}
.finding[data-severity="low"]{border-left-color:var(--low)}
.finding[data-severity="info"]{border-left-color:var(--info)}
.finding-head{display:flex;justify-content:space-between;align-items:flex-start;gap:10px;flex-wrap:wrap}
.finding h3,.action h3{margin:0 0 3px;font-size:13.5px}
.meta{font:500 11.5px var(--mono);color:var(--muted);margin:0 0 6px;word-break:break-word}
.evidence-box{
  padding:8px 11px;border-radius:8px;background:rgba(148,163,184,.07);
  border:1px solid var(--border);font-size:12px;color:var(--ink-2);margin:6px 0;
}
.tag{
  display:inline-flex;align-items:center;padding:2px 8px;border-radius:999px;
  font:700 10px var(--mono);text-transform:uppercase;letter-spacing:.04em;
  background:rgba(148,163,184,.14);color:var(--ink-2);margin:0 3px 3px 0;
}
.tag.critical{background:rgba(244,63,94,.16);color:#fda4af;border:1px solid rgba(244,63,94,.35)}
.tag.high{background:rgba(251,146,60,.16);color:#fdba74;border:1px solid rgba(251,146,60,.35)}
.tag.medium{background:rgba(250,204,21,.15);color:#fde047;border:1px solid rgba(250,204,21,.35)}
.tag.low{background:rgba(56,189,248,.16);color:#7dd3fc;border:1px solid rgba(56,189,248,.35)}
.tag.info{background:rgba(45,212,191,.16);color:#5eead4;border:1px solid rgba(45,212,191,.35)}
[data-theme="light"] .tag.critical{color:#be123c}
[data-theme="light"] .tag.high{color:#c2410c}
[data-theme="light"] .tag.medium{color:#a16207}
[data-theme="light"] .tag.low{color:#0369a1}
[data-theme="light"] .tag.info{color:#0f766e}
details{
  margin:7px 0;border-radius:10px;border:1px solid var(--border);
  background:rgba(148,163,184,.04);padding:7px 11px;
}
summary{
  cursor:pointer;font-weight:600;font-size:12px;color:var(--accent-2);
  list-style:none;display:flex;align-items:center;gap:6px;
}
summary::-webkit-details-marker{display:none}
summary::before{content:"▸";font-size:10px;transition:transform .16s ease;color:var(--accent)}
details[open]>summary::before{transform:rotate(90deg)}
details[open]>summary{margin-bottom:6px}
pre{
  margin:0;padding:10px 12px;border-radius:8px;background:#040812;color:#e2e8f0;
  border:1px solid var(--border);overflow-x:auto;font:11.5px/1.45 var(--mono);
  white-space:pre-wrap;word-break:break-word;
}
.copy-block{display:grid;grid-template-columns:1fr auto;gap:8px;align-items:start;margin:6px 0}
.copy{
  background:var(--surface);color:var(--accent);border:1px solid rgba(45,212,191,.36);
  border-radius:8px;padding:6px 10px;font:700 10.5px var(--mono);cursor:pointer;
}
.copy:hover{background:var(--accent);color:#04121b}
.relocation{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:10px}
.timeline{position:relative;padding-left:20px;margin:10px 0}
.timeline::before{
  content:"";position:absolute;left:7px;top:6px;bottom:6px;width:2px;
  background:linear-gradient(180deg,var(--accent),var(--accent-3),transparent);
}
.timeline-item{position:relative;margin-bottom:10px}
.timeline-dot{
  position:absolute;left:-18px;top:14px;width:10px;height:10px;border-radius:50%;
  background:var(--accent);border:2px solid var(--bg);box-shadow:0 0 0 3px rgba(45,212,191,.18);
}
.div-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:10px;margin:10px 0}
.div-card{padding:12px 14px;border-radius:11px;background:var(--surface-solid);border:1px solid var(--border)}
.div-card h4{margin:0 0 5px;font-size:13px}
.command-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:8px;margin:10px 0}
#toast{
  position:fixed;bottom:20px;right:20px;z-index:200;padding:9px 14px;border-radius:10px;
  background:var(--surface-solid);color:var(--accent);border:1px solid var(--accent);
  box-shadow:0 12px 28px rgba(0,0,0,.36);font:700 11.5px var(--mono);
  opacity:0;transform:translateY(12px);pointer-events:none;transition:opacity .2s ease,transform .2s ease;
}
#toast.show{opacity:1;transform:translateY(0)}
#back-top{
  position:fixed;bottom:20px;left:20px;z-index:90;width:36px;height:36px;border-radius:50%;
  background:var(--surface-solid);color:var(--accent);border:1px solid var(--border-strong);
  cursor:pointer;font-size:15px;opacity:0;pointer-events:none;transition:opacity .2s ease,transform .2s ease;
}
#back-top.show{opacity:1;pointer-events:auto}
@media(max-width:960px){
  .layout{grid-template-columns:1fr}
  aside.sidebar{position:static;height:auto;border-right:none;border-bottom:1px solid var(--border)}
  aside nav{display:flex;gap:4px;overflow-x:auto;padding-bottom:4px}
  aside nav a{white-space:nowrap;border-left:none;border-bottom:2px solid transparent}
  aside nav a.active{border-bottom-color:var(--accent)}
  main{padding:12px}
  section{padding:14px}
}
@media(prefers-reduced-motion:reduce){
  *{animation:none!important;transition:none!important}
}
@media print{
  body::before,#scroll-progress,#toast,#back-top,aside.sidebar,.tabbar-wrap,.topbar-right,.filters,.quick-chips,.copy,.spot-btn{display:none!important}
  .layout{display:block}
  section.tab-hidden{display:block!important}
  section{box-shadow:none;break-inside:avoid}
}
''';

const reportJs = r'''
(() => {
  const byId = id => document.getElementById(id);
  const rank = {critical:4,high:3,medium:2,low:1,info:0};

  // Theme toggle
  const themeBtn = byId('theme-toggle');
  const setTheme = t => {
    document.documentElement.setAttribute('data-theme', t);
    if (themeBtn) themeBtn.textContent = t === 'light' ? 'Dark Mode' : 'Light Mode';
  };
  setTheme('dark');
  if (themeBtn) {
    themeBtn.addEventListener('click', () => {
      const cur = document.documentElement.getAttribute('data-theme') || 'dark';
      setTheme(cur === 'dark' ? 'light' : 'dark');
    });
  }

  // Toast helper
  let toastTimer = null;
  const showToast = msg => {
    const t = byId('toast');
    if (!t) return;
    t.textContent = msg;
    t.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => t.classList.remove('show'), 1700);
  };

  // Compact Tab Workspace Controller
  const tabMap = {
    overview:'overview',health:'overview',project:'overview',inventory:'overview',
    findings:'findings',recommendations:'findings',roadmap:'findings',history:'findings',
    architecture:'code',structure:'code',naming:'code',dart:'code',flutter:'code',code:'code',state:'code',unused:'code',design:'code',
    packages:'platform',plugins:'platform',android:'platform',ios:'platform',network:'platform',storage:'platform',security:'platform',performance:'platform',memory:'platform',assets:'platform',testing:'platform',release:'platform',
    coverage:'docs',commands:'docs',references:'docs'
  };
  const tabBtns = [...document.querySelectorAll('.tab-btn[data-tab]')];
  const sections = [...document.querySelectorAll('main > section')];
  const navLinks = [...document.querySelectorAll('aside nav a')];
  let activeTab = 'overview';

  const switchTab = (tab, scrollTop = false) => {
    activeTab = tab;
    tabBtns.forEach(b => b.classList.toggle('active', b.dataset.tab === tab));
    sections.forEach(s => {
      const sTab = tabMap[s.id] || 'overview';
      const show = tab === 'all' || sTab === tab;
      s.classList.toggle('tab-hidden', !show);
    });
    if (scrollTop) window.scrollTo({top: 0, behavior: 'smooth'});
  };
  tabBtns.forEach(b => b.addEventListener('click', () => switchTab(b.dataset.tab, true)));
  switchTab('overview', false);

  const jumpToSection = (secId, extraAction) => {
    const sec = byId(secId);
    if (!sec) return;
    const sTab = tabMap[sec.id] || 'overview';
    if (activeTab !== 'all' && sTab !== activeTab) {
      switchTab(sTab, false);
    }
    if (extraAction) extraAction();
    navLinks.forEach(a => a.classList.toggle('active', a.getAttribute('href') === '#' + secId));
    sec.scrollIntoView({behavior: 'smooth', block: 'start'});
    sec.classList.remove('flash-highlight');
    void sec.offsetWidth;
    sec.classList.add('flash-highlight');
  };

  navLinks.forEach(a => {
    a.addEventListener('click', e => {
      e.preventDefault();
      jumpToSection(a.getAttribute('href').slice(1));
    });
  });

  // Scroll progress & back to top
  const prog = byId('scroll-progress');
  const backTop = byId('back-top');
  const onScroll = () => {
    const h = document.documentElement.scrollHeight - window.innerHeight;
    const pct = h > 0 ? Math.min(100, Math.max(0, (window.scrollY / h) * 100)) : 0;
    if (prog) prog.style.width = pct.toFixed(1) + '%';
    if (backTop) backTop.classList.toggle('show', window.scrollY > 360);
  };
  window.addEventListener('scroll', onScroll, {passive: true});
  onScroll();
  if (backTop) backTop.addEventListener('click', () => window.scrollTo({top: 0, behavior: 'smooth'}));

  // Animated radial SVG gauges
  requestAnimationFrame(() => {
    document.querySelectorAll('.ring-fg[data-pct]').forEach(el => {
      const pct = Math.max(0, Math.min(100, parseFloat(el.dataset.pct) || 0));
      const c = 163.4;
      el.style.strokeDashoffset = (c - (c * pct / 100)).toFixed(2);
    });
  });

  // Animated count-up KPI numbers
  const reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (!reduceMotion) {
    document.querySelectorAll('[data-count]').forEach(el => {
      const target = parseInt(el.dataset.count, 10);
      if (isNaN(target) || target === 0) return;
      const start = performance.now();
      const dur = 640;
      const tick = now => {
        const t = Math.min(1, (now - start) / dur);
        const eased = 1 - Math.pow(1 - t, 3);
        el.textContent = String(Math.round(target * eased));
        if (t < 1) requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    });
  }

  // Interactive Donut hover + click-to-filter findings
  const donutVal = byId('donut-val');
  const donutLbl = byId('donut-lbl');
  const defaultDonut = donutVal ? donutVal.textContent : '0';
  document.querySelectorAll('.donut-seg, .legend-row[data-sev]').forEach(el => {
    const sev = el.dataset.sev || el.dataset.label || '';
    const val = el.dataset.val;
    el.addEventListener('mouseenter', () => {
      if (donutVal && val != null) donutVal.textContent = val;
      if (donutLbl && sev) donutLbl.textContent = sev;
    });
    el.addEventListener('mouseleave', () => {
      if (donutVal) donutVal.textContent = defaultDonut;
      if (donutLbl) donutLbl.textContent = 'findings';
    });
    el.addEventListener('click', () => {
      jumpToSection('findings', () => {
        const sel = byId('severity');
        if (sel) sel.value = sev;
        applyFindings();
      });
    });
  });

  // Interactive 6-Division Radar vertex hover readout
  const radarOut = byId('radar-readout');
  document.querySelectorAll('.radar-dot[data-info]').forEach(dot => {
    dot.addEventListener('mouseenter', () => {
      if (radarOut) radarOut.textContent = dot.dataset.info;
    });
  });

  // Clickable hotspot bars & priority spotlight buttons -> jump straight to filtered findings/actions
  document.querySelectorAll('[data-jump-query]').forEach(el => {
    el.addEventListener('click', () => {
      const qVal = el.dataset.jumpQuery || '';
      const targetSec = el.dataset.jumpSection || 'findings';
      jumpToSection(targetSec, () => {
        if (targetSec === 'findings') {
          const inp = byId('q');
          if (inp) inp.value = qVal;
          const sel = byId('severity');
          if (sel) sel.value = '';
          applyFindings();
        } else if (targetSec === 'recommendations') {
          const inp = byId('action-search');
          if (inp) {
            inp.value = qVal;
            inp.dispatchEvent(new Event('input'));
          }
        }
      });
    });
  });

  // Interactive Architecture Module Graph
  document.querySelectorAll('.graph').forEach(graph => {
    const nodes = [...graph.querySelectorAll('.mod-node')];
    const edges = [...graph.querySelectorAll('.edge-line')];
    const info = graph.querySelector('.graph-inspector');
    let pinned = null;
    const focusNode = name => {
      if (!name) {
        graph.classList.remove('has-focus');
        nodes.forEach(n => n.classList.remove('lit'));
        edges.forEach(e => e.classList.remove('lit'));
        if (info) info.textContent = 'Hover or click any module node to trace incoming and outgoing dependencies.';
        return;
      }
      graph.classList.add('has-focus');
      const connected = new Set([name]);
      let inc = 0, out = 0;
      edges.forEach(e => {
        const match = e.dataset.from === name || e.dataset.to === name;
        e.classList.toggle('lit', match);
        if (match) {
          connected.add(e.dataset.from);
          connected.add(e.dataset.to);
          if (e.dataset.from === name) out++;
          if (e.dataset.to === name) inc++;
        }
      });
      nodes.forEach(n => n.classList.toggle('lit', connected.has(n.dataset.mod)));
      if (info) info.textContent = name + ' · ' + inc + ' incoming · ' + out + ' outgoing';
    };
    nodes.forEach(n => {
      n.addEventListener('mouseenter', () => { if (!pinned) focusNode(n.dataset.mod); });
      n.addEventListener('mouseleave', () => { if (!pinned) focusNode(null); });
      n.addEventListener('click', () => {
        pinned = pinned === n.dataset.mod ? null : n.dataset.mod;
        focusNode(pinned);
      });
    });
  });

  // Sidebar search
  const navSearch = byId('nav-search');
  if (navSearch) {
    navSearch.addEventListener('input', () => {
      const q = navSearch.value.trim().toLowerCase();
      navLinks.forEach(a => { a.style.display = !q || a.textContent.toLowerCase().includes(q) ? '' : 'none'; });
    });
  }

  // Findings explorer filtering & sorting
  const list = byId('finding-list');
  const cards = list ? [...list.querySelectorAll('.finding')] : [];
  const sevChips = [...document.querySelectorAll('.sev-chip[data-sev]')];
  const syncChips = val => sevChips.forEach(c => c.classList.toggle('active', c.dataset.sev === val));
  function applyFindings() {
    if (!list) return;
    const q = (byId('q')?.value || '').trim().toLowerCase();
    const sev = byId('severity')?.value || '';
    const kind = byId('kind')?.value || '';
    const dom = byId('domain')?.value || '';
    const sort = byId('sort')?.value || 'severity';
    syncChips(sev);
    const shown = cards.filter(c =>
      (!sev || c.dataset.severity === sev) &&
      (!kind || c.dataset.kind === kind) &&
      (!dom || c.dataset.domain.split(' ').includes(dom)) &&
      (!q || c.textContent.toLowerCase().includes(q))
    );
    shown.sort((a, b) =>
      sort === 'severity'
        ? (rank[b.dataset.severity] || 0) - (rank[a.dataset.severity] || 0)
        : a.dataset[sort].localeCompare(b.dataset[sort])
    );
    cards.forEach(c => { c.style.display = 'none'; });
    shown.forEach(c => { c.style.display = ''; list.appendChild(c); });
    const vis = byId('visible');
    if (vis) vis.textContent = 'Showing ' + shown.length + ' of ' + cards.length + ' findings';
  }
  ['q', 'severity', 'kind', 'domain', 'sort'].forEach(id => {
    const el = byId(id);
    if (el) {
      el.addEventListener('input', applyFindings);
      el.addEventListener('change', applyFindings);
    }
  });
  sevChips.forEach(c => {
    c.addEventListener('click', () => {
      const sel = byId('severity');
      if (sel) sel.value = c.dataset.sev;
      applyFindings();
    });
  });
  if (byId('reset')) {
    byId('reset').addEventListener('click', () => {
      ['q', 'severity', 'kind', 'domain'].forEach(id => { if (byId(id)) byId(id).value = ''; });
      if (byId('sort')) byId('sort').value = 'severity';
      applyFindings();
    });
  }
  const toggleAllBtn = byId('toggle-all-findings');
  if (toggleAllBtn && list) {
    let expanded = false;
    toggleAllBtn.addEventListener('click', () => {
      expanded = !expanded;
      list.querySelectorAll('details').forEach(d => { d.open = expanded; });
      toggleAllBtn.textContent = expanded ? 'Collapse All Details' : 'Expand All Details';
    });
  }
  applyFindings();

  // Simple search filters
  const filterItems = (inputId, selector) => {
    const el = byId(inputId);
    if (!el) return;
    el.addEventListener('input', () => {
      const q = el.value.trim().toLowerCase();
      document.querySelectorAll(selector).forEach(node => {
        node.style.display = !q || node.textContent.toLowerCase().includes(q) ? '' : 'none';
      });
    });
  };
  filterItems('package-search', '#package-table tbody tr');
  filterItems('action-search', '#action-list .timeline-item');
  filterItems('command-search', '#command-list .command');

  // Coverage table search + status chips
  const covInput = byId('coverage-search');
  const covChips = [...document.querySelectorAll('.sev-chip[data-cov]')];
  let covStatus = '';
  const applyCoverage = () => {
    const q = (covInput?.value || '').trim().toLowerCase();
    document.querySelectorAll('#coverage-table tbody tr').forEach(tr => {
      const rowStatus = (tr.dataset.status || '').toLowerCase();
      const okStatus = !covStatus || rowStatus === covStatus;
      const okQuery = !q || tr.textContent.toLowerCase().includes(q);
      tr.style.display = okStatus && okQuery ? '' : 'none';
    });
  };
  if (covInput) covInput.addEventListener('input', applyCoverage);
  covChips.forEach(c => {
    c.addEventListener('click', () => {
      covStatus = c.dataset.cov;
      covChips.forEach(x => x.classList.toggle('active', x === c));
      applyCoverage();
    });
  });

  // Copy buttons with toast feedback
  document.querySelectorAll('.copy').forEach(btn => {
    btn.addEventListener('click', async () => {
      const text = btn.previousElementSibling?.textContent || '';
      try {
        await navigator.clipboard.writeText(text);
        btn.textContent = 'Copied';
        showToast('Copied to clipboard');
      } catch (_) {
        btn.textContent = 'Select';
        showToast('Select text manually to copy');
      }
      setTimeout(() => { btn.textContent = 'Copy'; }, 1400);
    });
  });
})();
''';
