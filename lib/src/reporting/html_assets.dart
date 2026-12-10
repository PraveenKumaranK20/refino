part of 'html_renderer.dart';

const reportCss = r'''
:root{
  --bg:#060a14;
  --bg-2:#0b1222;
  --surface:rgba(15,23,42,.78);
  --surface-solid:#0f172a;
  --surface-hover:rgba(30,41,59,.88);
  --border:rgba(148,163,184,.16);
  --border-strong:rgba(56,189,248,.34);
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
  --shadow:0 18px 45px rgba(2,6,23,.48);
  --radius:16px;
  --mono:ui-monospace,"SFMono-Regular",Menlo,Monaco,Consolas,"Liberation Mono",monospace;
  --sans:Inter,-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;
}
[data-theme="light"]{
  --bg:#f4f7fb;
  --bg-2:#eaf0f8;
  --surface:rgba(255,255,255,.88);
  --surface-solid:#ffffff;
  --surface-hover:#f8fafc;
  --border:rgba(15,23,42,.11);
  --border-strong:rgba(8,145,178,.36);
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
  --shadow:0 12px 32px rgba(15,23,42,.08);
}
*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{
  margin:0;
  font-family:var(--sans);
  color:var(--ink);
  background:var(--bg);
  line-height:1.58;
  overflow-x:hidden;
  min-height:100vh;
}
body::before{
  content:"";
  position:fixed;
  inset:0;
  z-index:-2;
  background:
    radial-gradient(900px 520px at 8% -6%,rgba(45,212,191,.16),transparent 62%),
    radial-gradient(760px 480px at 92% 4%,rgba(56,189,248,.14),transparent 60%),
    radial-gradient(640px 520px at 50% 100%,rgba(129,140,248,.12),transparent 62%);
  pointer-events:none;
  animation:auroraShift 18s ease-in-out infinite alternate;
}
[data-theme="light"] body::before{
  opacity:.55;
}
@keyframes auroraShift{
  0%{transform:translate3d(0,0,0) scale(1)}
  50%{transform:translate3d(-1.5%,1%,0) scale(1.04)}
  100%{transform:translate3d(1.5%,-1%,0) scale(1.02)}
}
@keyframes pulseDot{
  0%,100%{transform:scale(1);opacity:1;box-shadow:0 0 0 0 rgba(45,212,191,.65)}
  50%{transform:scale(1.18);opacity:.88;box-shadow:0 0 0 8px rgba(45,212,191,0)}
}
@keyframes edgeFlow{
  to{stroke-dashoffset:-24}
}
@keyframes barGrow{
  from{transform:scaleX(0)}
  to{transform:scaleX(1)}
}
@keyframes fadeUp{
  from{opacity:0;transform:translateY(16px)}
  to{opacity:1;transform:translateY(0)}
}
@keyframes shimmer{
  0%{background-position:-200% 0}
  100%{background-position:200% 0}
}
#scroll-progress{
  position:fixed;
  top:0;
  left:0;
  height:3px;
  width:0%;
  z-index:100;
  background:linear-gradient(90deg,var(--accent),var(--accent-2),var(--accent-3));
  box-shadow:0 0 12px rgba(45,212,191,.7);
  transition:width .08s linear;
}
.skip{position:absolute;left:-999px}
.skip:focus{
  left:16px;top:16px;z-index:200;
  background:var(--surface-solid);color:var(--ink);
  padding:10px 14px;border-radius:10px;border:1px solid var(--accent);
}
header.topbar{
  position:sticky;
  top:0;
  z-index:50;
  display:flex;
  justify-content:space-between;
  align-items:center;
  gap:16px;
  padding:14px 26px;
  background:rgba(6,10,20,.78);
  backdrop-filter:blur(18px);
  -webkit-backdrop-filter:blur(18px);
  border-bottom:1px solid var(--border);
}
[data-theme="light"] header.topbar{
  background:rgba(255,255,255,.82);
}
.brand{display:flex;align-items:center;gap:12px}
.brand-logo{
  font-size:24px;
  font-weight:800;
  letter-spacing:-.04em;
  background:linear-gradient(120deg,var(--accent),var(--accent-2),var(--accent-3));
  -webkit-background-clip:text;
  background-clip:text;
  color:transparent;
}
.brand-pill{
  display:inline-flex;
  align-items:center;
  gap:7px;
  font-size:11px;
  font-weight:600;
  letter-spacing:.08em;
  text-transform:uppercase;
  color:var(--accent);
  background:var(--accent-soft);
  border:1px solid rgba(45,212,191,.28);
  padding:4px 10px;
  border-radius:999px;
}
.pulse-dot{
  width:7px;height:7px;border-radius:50%;
  background:var(--accent);
  animation:pulseDot 2.2s ease-in-out infinite;
}
.topbar-right{display:flex;align-items:center;gap:10px;flex-wrap:wrap;justify-content:flex-end}
.header-meta{text-align:right;font-size:13px;font-weight:600}
.header-meta small{display:block;font-size:11px;font-weight:500;color:var(--muted);font-family:var(--mono)}
.btn-ghost{
  display:inline-flex;align-items:center;gap:6px;
  background:var(--surface);
  color:var(--ink);
  border:1px solid var(--border);
  border-radius:10px;
  padding:7px 12px;
  font:600 12px var(--sans);
  cursor:pointer;
  transition:transform .16s ease,border-color .16s ease,background .16s ease;
}
.btn-ghost:hover{transform:translateY(-1px);border-color:var(--accent);background:var(--surface-hover)}
.btn-ghost:active{transform:translateY(0)}
.layout{
  display:grid;
  grid-template-columns:272px minmax(0,1fr);
  max-width:1520px;
  margin:0 auto;
  gap:0;
}
aside.sidebar{
  position:sticky;
  top:64px;
  height:calc(100vh - 64px);
  overflow-y:auto;
  padding:18px 14px 28px;
  border-right:1px solid var(--border);
  background:rgba(11,18,34,.55);
  backdrop-filter:blur(12px);
}
[data-theme="light"] aside.sidebar{
  background:rgba(255,255,255,.65);
}
aside.sidebar::-webkit-scrollbar{width:6px}
aside.sidebar::-webkit-scrollbar-thumb{background:var(--border);border-radius:999px}
.nav-label{
  font:700 10px var(--mono);
  letter-spacing:.14em;
  color:var(--muted);
  text-transform:uppercase;
  margin:4px 8px 10px;
}
#nav-search{
  width:100%;
  margin:0 0 12px;
  padding:8px 10px;
  font-size:12px;
  border-radius:10px;
  border:1px solid var(--border);
  background:var(--surface);
  color:var(--ink);
}
aside nav a{
  display:flex;
  justify-content:space-between;
  align-items:center;
  gap:8px;
  padding:8px 10px;
  margin-bottom:2px;
  border-radius:10px;
  color:var(--ink-2);
  text-decoration:none;
  font-size:13px;
  font-weight:500;
  border-left:2px solid transparent;
  transition:all .16s ease;
}
aside nav a:hover{
  background:var(--surface-hover);
  color:var(--ink);
  transform:translateX(2px);
}
aside nav a.active{
  background:linear-gradient(90deg,var(--accent-soft),transparent);
  color:var(--accent);
  font-weight:600;
  border-left-color:var(--accent);
}
.nav-badge{
  font:700 10px var(--mono);
  padding:2px 7px;
  border-radius:999px;
  background:var(--surface);
  border:1px solid var(--border);
  color:var(--muted);
}
aside nav a.active .nav-badge{
  background:var(--accent-soft);
  color:var(--accent);
  border-color:rgba(45,212,191,.35);
}
main{
  padding:26px 32px 72px;
  min-width:0;
}
section{
  background:var(--surface);
  backdrop-filter:blur(14px);
  -webkit-backdrop-filter:blur(14px);
  border:1px solid var(--border);
  border-radius:var(--radius);
  padding:26px 28px;
  margin-bottom:22px;
  box-shadow:var(--shadow);
  scroll-margin-top:80px;
  opacity:0;
  transform:translateY(14px);
  transition:opacity .48s cubic-bezier(.22,1,.36,1),transform .48s cubic-bezier(.22,1,.36,1),border-color .22s ease;
}
section.in-view{opacity:1;transform:translateY(0)}
section:hover{border-color:rgba(148,163,184,.28)}
.eyebrow{
  font:700 11px var(--mono);
  letter-spacing:.14em;
  color:var(--accent);
  text-transform:uppercase;
  margin-bottom:6px;
}
h1{
  margin:4px 0 8px;
  font-size:clamp(26px,3.4vw,38px);
  line-height:1.12;
  letter-spacing:-.03em;
  background:linear-gradient(125deg,var(--ink) 40%,var(--accent-2));
  -webkit-background-clip:text;
  background-clip:text;
  color:transparent;
}
h2{margin:0 0 8px;font-size:22px;letter-spacing:-.02em}
h3{margin:20px 0 10px;font-size:15px;letter-spacing:-.01em;color:var(--ink)}
.muted{color:var(--muted);font-size:13px}
.hero-banner{
  position:relative;
  overflow:hidden;
  border-radius:16px;
  padding:24px 26px;
  margin:0 0 22px;
  background:linear-gradient(135deg,rgba(15,23,42,.92),rgba(13,148,136,.16) 55%,rgba(56,189,248,.14));
  border:1px solid var(--border-strong);
}
[data-theme="light"] .hero-banner{
  background:linear-gradient(135deg,#ffffff,rgba(13,148,136,.08) 55%,rgba(2,132,199,.08));
}
.hero-banner::after{
  content:"";
  position:absolute;
  inset:0;
  background:linear-gradient(110deg,transparent 25%,rgba(255,255,255,.06) 50%,transparent 75%);
  background-size:200% 100%;
  animation:shimmer 7s linear infinite;
  pointer-events:none;
}
.hero-meta-row{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0 14px}
.chip{
  display:inline-flex;align-items:center;gap:6px;
  font:600 11px var(--mono);
  padding:4px 10px;
  border-radius:999px;
  background:var(--surface-solid);
  border:1px solid var(--border);
  color:var(--ink-2);
}
.chip.accent{color:var(--accent);border-color:rgba(45,212,191,.38);background:var(--accent-soft)}
.notice{
  padding:12px 15px;
  border-radius:12px;
  background:var(--accent-soft);
  border:1px solid rgba(45,212,191,.28);
  border-left:4px solid var(--accent);
  color:var(--ink-2);
  font-size:13px;
  margin:14px 0;
}
.gauge-grid{
  display:grid;
  grid-template-columns:repeat(auto-fit,minmax(220px,1fr));
  gap:14px;
  margin:18px 0;
}
.gauge-card{
  display:flex;
  align-items:center;
  gap:16px;
  padding:16px 18px;
  border-radius:14px;
  background:var(--surface-solid);
  border:1px solid var(--border);
  transition:transform .2s ease,border-color .2s ease,box-shadow .2s ease;
}
.gauge-card:hover{
  transform:translateY(-3px);
  border-color:var(--border-strong);
  box-shadow:0 12px 28px rgba(45,212,191,.12);
}
.ring-wrap{position:relative;width:74px;height:74px;flex-shrink:0}
.ring-wrap svg{width:74px;height:74px;transform:rotate(-90deg)}
.ring-bg{fill:none;stroke:var(--border);stroke-width:7}
.ring-fg{
  fill:none;
  stroke-width:7;
  stroke-linecap:round;
  stroke-dasharray:188.5;
  stroke-dashoffset:188.5;
  transition:stroke-dashoffset 1.25s cubic-bezier(.22,1,.36,1);
}
.ring-val{
  position:absolute;inset:0;
  display:flex;align-items:center;justify-content:center;
  font:800 15px var(--mono);color:var(--ink);
}
.gauge-info span{display:block;font-size:12px;font-weight:700;color:var(--ink);text-transform:uppercase;letter-spacing:.04em}
.gauge-info small{display:block;font-size:12px;color:var(--muted);margin-top:3px}
.grid{
  display:grid;
  grid-template-columns:repeat(auto-fit,minmax(160px,1fr));
  gap:12px;
  margin:16px 0;
}
.metric{
  position:relative;
  overflow:hidden;
  padding:15px 16px;
  border-radius:14px;
  background:var(--surface-solid);
  border:1px solid var(--border);
  transition:transform .18s ease,border-color .18s ease;
}
.metric:hover{transform:translateY(-2px);border-color:var(--border-strong)}
.metric::before{
  content:"";
  position:absolute;top:0;left:0;right:0;height:2px;
  background:linear-gradient(90deg,var(--accent),var(--accent-2));
  opacity:.7;
}
.metric span{display:block;font-size:11px;font-weight:600;letter-spacing:.05em;text-transform:uppercase;color:var(--muted)}
.metric strong{display:block;font:800 26px var(--mono);color:var(--ink);margin:5px 0 2px;letter-spacing:-.02em}
.metric small{display:block;font-size:11px;color:var(--muted)}
.columns{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:16px;margin:16px 0}
.panel{
  background:var(--surface-solid);
  border:1px solid var(--border);
  border-radius:14px;
  padding:18px;
}
.panel h3{margin-top:0}
.donut-layout{display:flex;align-items:center;gap:22px;flex-wrap:wrap}
.donut-box{position:relative;width:152px;height:152px;flex-shrink:0}
.donut-box svg{width:152px;height:152px;transform:rotate(-90deg)}
.donut-seg{transition:stroke-width .2s ease,opacity .2s ease;cursor:pointer}
.donut-seg:hover{stroke-width:22;opacity:1}
.donut-center{
  position:absolute;inset:0;
  display:flex;flex-direction:column;align-items:center;justify-content:center;
  pointer-events:none;text-align:center;
}
.donut-center b{font:800 24px var(--mono);color:var(--ink);line-height:1}
.donut-center small{font-size:11px;color:var(--muted);margin-top:4px;text-transform:uppercase;letter-spacing:.06em}
.donut-legend{flex:1;min-width:140px;display:grid;gap:7px}
.legend-row{
  display:flex;align-items:center;justify-content:space-between;
  font-size:12px;padding:4px 8px;border-radius:8px;
  background:rgba(148,163,184,.06);
}
.legend-left{display:flex;align-items:center;gap:8px;font-weight:600;text-transform:capitalize}
.legend-dot{width:9px;height:9px;border-radius:50%}
.bars{display:grid;gap:10px}
.bar-row{display:grid;grid-template-columns:116px 1fr 44px;gap:10px;align-items:center;font-size:12px}
.bar-row span{color:var(--ink-2);font-weight:600;text-transform:capitalize}
.bar-row b{font:700 12px var(--mono);text-align:right;color:var(--ink)}
.track{height:10px;background:rgba(148,163,184,.14);border-radius:999px;overflow:hidden}
.track>div{
  height:100%;
  border-radius:999px;
  background:linear-gradient(90deg,var(--accent),var(--accent-2));
  transform-origin:left center;
  animation:barGrow .9s cubic-bezier(.22,1,.36,1) both;
}
.track>div.sev-critical{background:linear-gradient(90deg,#f43f5e,#fb7185)}
.track>div.sev-high{background:linear-gradient(90deg,#ea580c,#fb923c)}
.track>div.sev-medium{background:linear-gradient(90deg,#ca8a04,#facc15)}
.track>div.sev-low{background:linear-gradient(90deg,#0284c7,#38bdf8)}
.track>div.sev-info{background:linear-gradient(90deg,#0d9488,#2dd4bf)}
.table-wrap{
  overflow-x:auto;
  border-radius:12px;
  border:1px solid var(--border);
  background:var(--surface-solid);
  margin:10px 0;
}
table{width:100%;border-collapse:collapse;font-size:13px}
th,td{padding:10px 12px;border-bottom:1px solid var(--border);text-align:left;vertical-align:top}
th{
  font:700 11px var(--mono);
  text-transform:uppercase;
  letter-spacing:.06em;
  color:var(--muted);
  background:rgba(148,163,184,.07);
}
tbody tr{transition:background .14s ease}
tbody tr:hover{background:rgba(45,212,191,.06)}
tbody tr:last-child td{border-bottom:none}
.graph{
  border-radius:14px;
  background:var(--surface-solid);
  border:1px solid var(--border);
  padding:16px;
  margin:12px 0;
}
.graph svg{width:100%;height:auto;display:block}
.graph .edge-line{
  stroke-dasharray:6 6;
  animation:edgeFlow 1.8s linear infinite;
  transition:stroke .2s ease,opacity .2s ease,stroke-width .2s ease;
}
.graph .mod-node{cursor:pointer;transition:opacity .2s ease,transform .2s ease}
.graph.has-focus .mod-node{opacity:.28}
.graph.has-focus .mod-node.lit{opacity:1}
.graph.has-focus .edge-line{opacity:.10}
.graph.has-focus .edge-line.lit{opacity:1;stroke:var(--accent);stroke-width:2.4}
.graph-inspector{
  margin-top:10px;
  padding:9px 13px;
  border-radius:10px;
  font:600 12px var(--mono);
  color:var(--accent);
  background:var(--accent-soft);
  border:1px solid rgba(45,212,191,.28);
}
.filters{
  display:grid;
  grid-template-columns:repeat(auto-fit,minmax(145px,1fr));
  gap:10px;
  align-items:end;
  margin:12px 0 14px;
  padding:14px;
  border-radius:14px;
  background:var(--surface-solid);
  border:1px solid var(--border);
}
label{display:block;font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:.05em;color:var(--muted)}
input,select,button{font:inherit}
input,select{
  width:100%;
  padding:9px 11px;
  margin-top:5px;
  border:1px solid var(--border);
  border-radius:10px;
  background:var(--bg-2);
  color:var(--ink);
  font-size:13px;
  transition:border-color .16s ease,box-shadow .16s ease;
}
input:focus,select:focus{
  outline:none;
  border-color:var(--accent);
  box-shadow:0 0 0 3px rgba(45,212,191,.18);
}
.quick-chips{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0 12px;align-items:center}
.sev-chip{
  display:inline-flex;align-items:center;gap:6px;
  padding:6px 12px;border-radius:999px;
  font:700 12px var(--sans);
  cursor:pointer;
  background:var(--surface-solid);
  color:var(--ink-2);
  border:1px solid var(--border);
  transition:all .16s ease;
}
.sev-chip:hover{transform:translateY(-1px);border-color:var(--accent)}
.sev-chip.active{background:var(--accent-soft);color:var(--accent);border-color:var(--accent)}
.toolbar-row{display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;margin:8px 0 14px}
button.btn-primary{
  padding:9px 14px;border-radius:10px;
  background:linear-gradient(120deg,var(--accent),var(--accent-2));
  color:#04121b;font-weight:700;border:none;cursor:pointer;
  transition:transform .15s ease,filter .15s ease;
}
button.btn-primary:hover{transform:translateY(-1px);filter:brightness(1.08)}
.finding,.action{
  position:relative;
  background:var(--surface-solid);
  border:1px solid var(--border);
  border-left:4px solid var(--accent);
  border-radius:14px;
  padding:16px 18px;
  margin:12px 0;
  transition:transform .18s ease,border-color .18s ease,box-shadow .18s ease;
}
.finding:hover,.action:hover{
  transform:translateY(-2px);
  box-shadow:0 12px 28px rgba(2,6,23,.26);
}
.finding[data-severity="critical"]{border-left-color:var(--crit)}
.finding[data-severity="high"]{border-left-color:var(--high)}
.finding[data-severity="medium"]{border-left-color:var(--med)}
.finding[data-severity="low"]{border-left-color:var(--low)}
.finding[data-severity="info"]{border-left-color:var(--info)}
.finding-head{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;flex-wrap:wrap}
.finding h3,.action h3{margin:0 0 6px;font-size:15px}
.meta{font:500 12px var(--mono);color:var(--muted);margin:0 0 8px;word-break:break-word}
.evidence-box{
  padding:10px 13px;
  border-radius:10px;
  background:rgba(148,163,184,.07);
  border:1px solid var(--border);
  font-size:13px;
  color:var(--ink-2);
  margin:10px 0;
}
.tag{
  display:inline-flex;align-items:center;
  padding:3px 9px;border-radius:999px;
  font:700 11px var(--mono);
  text-transform:uppercase;
  letter-spacing:.04em;
  background:rgba(148,163,184,.14);
  color:var(--ink-2);
  margin:0 4px 4px 0;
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
.tag.status-evaluated{background:rgba(52,211,153,.16);color:var(--ok)}
.tag.status-partial{background:rgba(250,204,21,.15);color:var(--med)}
.tag.status-not_assessed{background:rgba(148,163,184,.14);color:var(--muted)}
.tag.status-error{background:rgba(244,63,94,.18);color:var(--crit)}
details{
  margin:10px 0;
  border-radius:12px;
  border:1px solid var(--border);
  background:rgba(148,163,184,.04);
  padding:8px 13px;
}
summary{
  cursor:pointer;
  font-weight:600;
  font-size:13px;
  color:var(--accent-2);
  list-style:none;
  display:flex;
  align-items:center;
  gap:8px;
}
summary::-webkit-details-marker{display:none}
summary::before{
  content:"▸";
  display:inline-block;
  font-size:11px;
  transition:transform .18s ease;
  color:var(--accent);
}
details[open]>summary::before{transform:rotate(90deg)}
details[open]>summary{margin-bottom:8px}
pre{
  margin:0;
  padding:12px 14px;
  border-radius:10px;
  background:#040812;
  color:#e2e8f0;
  border:1px solid var(--border);
  overflow-x:auto;
  font:12px/1.5 var(--mono);
  white-space:pre-wrap;
  word-break:break-word;
}
[data-theme="light"] pre{background:#0f172a;color:#f1f5f9}
.copy-block{display:grid;grid-template-columns:1fr auto;gap:8px;align-items:start;margin:8px 0}
.copy{
  background:var(--surface);
  color:var(--accent);
  border:1px solid rgba(45,212,191,.36);
  border-radius:9px;
  padding:8px 12px;
  font:700 11px var(--mono);
  cursor:pointer;
  transition:all .16s ease;
}
.copy:hover{background:var(--accent);color:#04121b}
.relocation{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:12px}
.timeline{position:relative;padding-left:24px;margin:14px 0}
.timeline::before{
  content:"";
  position:absolute;left:8px;top:6px;bottom:6px;width:2px;
  background:linear-gradient(180deg,var(--accent),var(--accent-3),transparent);
}
.timeline-item{position:relative;margin-bottom:14px}
.timeline-dot{
  position:absolute;left:-21px;top:18px;width:12px;height:12px;border-radius:50%;
  background:var(--accent);border:2px solid var(--bg);
  box-shadow:0 0 0 4px rgba(45,212,191,.18);
}
.div-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px;margin:14px 0}
.div-card{
  padding:16px;border-radius:14px;
  background:var(--surface-solid);border:1px solid var(--border);
  transition:transform .18s ease,border-color .18s ease;
}
.div-card:hover{transform:translateY(-2px);border-color:var(--border-strong)}
.div-card h4{margin:0 0 8px;font-size:14px}
.command-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:10px;margin:12px 0}
#toast{
  position:fixed;
  bottom:24px;
  right:24px;
  z-index:200;
  padding:11px 16px;
  border-radius:12px;
  background:var(--surface-solid);
  color:var(--accent);
  border:1px solid var(--accent);
  box-shadow:0 16px 36px rgba(0,0,0,.38);
  font:700 12px var(--mono);
  opacity:0;
  transform:translateY(14px);
  pointer-events:none;
  transition:opacity .22s ease,transform .22s ease;
}
#toast.show{opacity:1;transform:translateY(0)}
#back-top{
  position:fixed;
  bottom:24px;
  left:24px;
  z-index:90;
  width:40px;height:40px;border-radius:50%;
  background:var(--surface-solid);
  color:var(--accent);
  border:1px solid var(--border-strong);
  cursor:pointer;
  font-size:16px;
  opacity:0;
  pointer-events:none;
  transition:opacity .2s ease,transform .2s ease;
  box-shadow:var(--shadow);
}
#back-top.show{opacity:1;pointer-events:auto}
#back-top:hover{transform:translateY(-2px);background:var(--accent);color:#04121b}
@media(max-width:960px){
  .layout{grid-template-columns:1fr}
  aside.sidebar{
    position:static;height:auto;border-right:none;border-bottom:1px solid var(--border);
  }
  aside nav{display:flex;gap:6px;overflow-x:auto;padding-bottom:6px}
  aside nav a{white-space:nowrap;border-left:none;border-bottom:2px solid transparent}
  aside nav a.active{border-bottom-color:var(--accent)}
  main{padding:16px}
  section{padding:18px}
}
@media(prefers-reduced-motion:reduce){
  *{animation:none!important;transition:none!important}
  section{opacity:1;transform:none}
}
@media print{
  body::before,#scroll-progress,#toast,#back-top,aside.sidebar,.topbar-right,.filters,.quick-chips,.copy{display:none!important}
  .layout{display:block}
  section{opacity:1!important;transform:none!important;box-shadow:none;break-inside:avoid}
}
''';

const reportJs = r'''
(() => {
  const byId = id => document.getElementById(id);
  const rank = {critical:4,high:3,medium:2,low:1,info:0};

  // Theme toggle (dark default, light optional)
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
    toastTimer = setTimeout(() => t.classList.remove('show'), 1800);
  };

  // Scroll progress bar & back-to-top button
  const prog = byId('scroll-progress');
  const backTop = byId('back-top');
  const onScroll = () => {
    const h = document.documentElement.scrollHeight - window.innerHeight;
    const pct = h > 0 ? Math.min(100, Math.max(0, (window.scrollY / h) * 100)) : 0;
    if (prog) prog.style.width = pct.toFixed(1) + '%';
    if (backTop) backTop.classList.toggle('show', window.scrollY > 420);
  };
  window.addEventListener('scroll', onScroll, {passive: true});
  onScroll();
  if (backTop) backTop.addEventListener('click', () => window.scrollTo({top: 0, behavior: 'smooth'}));

  // Scroll-reveal & Scroll-spy for sections
  const sections = [...document.querySelectorAll('main > section')];
  const navLinks = [...document.querySelectorAll('aside nav a')];
  const navByHref = new Map(navLinks.map(a => [a.getAttribute('href'), a]));
  if ('IntersectionObserver' in window) {
    const revealObs = new IntersectionObserver(entries => {
      for (const e of entries) {
        if (e.isIntersecting) {
          e.target.classList.add('in-view');
          revealObs.unobserve(e.target);
        }
      }
    }, {threshold: 0.04, rootMargin: '0px 0px -20px 0px'});
    sections.forEach(s => revealObs.observe(s));

    const spyObs = new IntersectionObserver(entries => {
      for (const e of entries) {
        if (e.isIntersecting) {
          navLinks.forEach(a => a.classList.remove('active'));
          const active = navByHref.get('#' + e.target.id);
          if (active) active.classList.add('active');
        }
      }
    }, {rootMargin: '-18% 0px -68% 0px'});
    sections.forEach(s => spyObs.observe(s));
  } else {
    sections.forEach(s => s.classList.add('in-view'));
  }
  if (sections[0]) sections[0].classList.add('in-view');
  if (navLinks[0]) navLinks[0].classList.add('active');

  // Animated radial SVG gauges
  requestAnimationFrame(() => {
    document.querySelectorAll('.ring-fg[data-pct]').forEach(el => {
      const pct = Math.max(0, Math.min(100, parseFloat(el.dataset.pct) || 0));
      const c = 188.5;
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
      const dur = 680;
      const tick = now => {
        const t = Math.min(1, (now - start) / dur);
        const eased = 1 - Math.pow(1 - t, 3);
        el.textContent = String(Math.round(target * eased));
        if (t < 1) requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    });
  }

  // Interactive Donut hover center update
  const donutCenterVal = byId('donut-val');
  const donutCenterLbl = byId('donut-lbl');
  const defaultVal = donutCenterVal ? donutCenterVal.textContent : '';
  document.querySelectorAll('.donut-seg').forEach(seg => {
    seg.addEventListener('mouseenter', () => {
      if (donutCenterVal) donutCenterVal.textContent = seg.dataset.val || '0';
      if (donutCenterLbl) donutCenterLbl.textContent = seg.dataset.label || 'total';
    });
    seg.addEventListener('mouseleave', () => {
      if (donutCenterVal) donutCenterVal.textContent = defaultVal;
      if (donutCenterLbl) donutCenterLbl.textContent = 'findings';
    });
  });

  // Interactive Architecture Module Graph hover/click highlighting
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
      if (info) info.textContent = name + ' · ' + inc + ' incoming edge(s) · ' + out + ' outgoing edge(s)';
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

  // Sidebar section filter
  const navSearch = byId('nav-search');
  if (navSearch) {
    navSearch.addEventListener('input', () => {
      const q = navSearch.value.trim().toLowerCase();
      navLinks.forEach(a => {
        a.style.display = !q || a.textContent.toLowerCase().includes(q) ? '' : 'none';
      });
    });
  }

  // Findings explorer filtering, sorting & quick severity chips
  const list = byId('finding-list');
  const cards = list ? [...list.querySelectorAll('.finding')] : [];
  const sevChips = [...document.querySelectorAll('.sev-chip[data-sev]')];
  const syncChips = val => sevChips.forEach(c => c.classList.toggle('active', c.dataset.sev === val));
  const apply = () => {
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
  };
  ['q', 'severity', 'kind', 'domain', 'sort'].forEach(id => {
    const el = byId(id);
    if (el) {
      el.addEventListener('input', apply);
      el.addEventListener('change', apply);
    }
  });
  sevChips.forEach(c => {
    c.addEventListener('click', () => {
      const sel = byId('severity');
      if (sel) sel.value = c.dataset.sev;
      apply();
    });
  });
  if (byId('reset')) {
    byId('reset').addEventListener('click', () => {
      ['q', 'severity', 'kind', 'domain'].forEach(id => { if (byId(id)) byId(id).value = ''; });
      if (byId('sort')) byId('sort').value = 'severity';
      apply();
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
  apply();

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
  filterItems('action-search', '#action-list .action');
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
        btn.textContent = 'Select & Copy';
        showToast('Clipboard unavailable — select text manually');
      }
      setTimeout(() => { btn.textContent = 'Copy'; }, 1500);
    });
  });
})();
''';
