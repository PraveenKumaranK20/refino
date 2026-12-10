part of 'html_renderer.dart';

const reportCss = r'''
*{box-sizing:border-box}
body{
  margin:0;
  font:15px/1.65 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;
  color:#16314b;
  background:#f5f8fc;
}
.skip{position:absolute;left:-9999px}
.skip:focus{
  left:12px;top:12px;z-index:20;
  background:#ffffff;color:#02569b;
  padding:8px 12px;border:2px solid #13b9fd;border-radius:6px;
}
header{
  height:68px;
  background:#ffffff;
  border-bottom:1px solid #dce5ef;
  display:flex;align-items:center;justify-content:space-between;
  padding:0 28px;
  position:sticky;top:0;z-index:5;
}
.brand{display:flex;align-items:center;gap:10px}
.mark{width:28px;height:28px;display:inline-block;flex-shrink:0}
.brand b{font-size:25px;letter-spacing:-1.2px;color:#02569b}
.header-note{font-size:12px;color:#53677d}
.layout{
  display:grid;
  grid-template-columns:244px minmax(0,1fr);
  max-width:1580px;
  margin:auto;
}
aside{
  padding:18px 16px;
  position:sticky;top:68px;
  height:calc(100vh - 68px);
  overflow:auto;
  background:#ffffff;
  border-right:1px solid #dce5ef;
}
aside small{
  display:block;
  margin:18px 12px 8px;
  font-size:11px;letter-spacing:.09em;
  color:#607387;font-weight:700;
}
aside small:first-child{margin-top:4px}
nav button{
  display:flex;justify-content:space-between;align-items:center;gap:8px;
  width:100%;text-align:left;
  background:none;color:#314a63;border:0;
  padding:8px 12px;border-radius:7px;margin:2px 0;
  font-weight:550;font-size:14px;cursor:pointer;
}
nav button:hover{background:#f0f6fc;color:#02569b}
nav button.active{
  background:#e8f3ff;color:#02569b;font-weight:650;
  box-shadow:inset 3px 0 #027dfd;
}
.nav-pill{
  font-size:11px;font-weight:650;
  color:#02569b;background:#edf6ff;
  border:1px solid #cce2f8;border-radius:999px;
  padding:1px 7px;
}
main{
  min-width:0;
  padding:32px;
  max-width:1200px;
  width:100%;
  margin:auto;
}
.view[hidden]{display:none}
h1{font-size:clamp(24px,2.7vw,34px);line-height:1.18;margin:8px 0 16px;letter-spacing:-.02em;color:#0f2740}
h2{font-size:19px;margin:0 0 12px;line-height:1.35;color:#12304d}
h3{font-size:16.5px;line-height:1.35;margin:3px 0;color:#12304d}
h4{font-size:13px;color:#02569b;margin:14px 0 4px;text-transform:uppercase;letter-spacing:.04em}
p{margin:8px 0 12px}
.hero{
  padding:22px 26px;
  background:#e8f4ff;
  border-left:4px solid #027dfd;
  border-radius:12px;
  margin-bottom:22px;
}
.hero p{max-width:740px}
.eyebrow,small{font-size:12px;color:#526e88;font-weight:600}
.eyebrow{letter-spacing:.12em;text-transform:uppercase}
.metrics{
  display:grid;
  grid-template-columns:repeat(4,minmax(0,1fr));
  gap:12px;
  margin-bottom:22px;
}
.metrics div,.panel,.task{
  background:#ffffff;
  border:1px solid #dce5ef;
  border-radius:12px;
  padding:20px 22px;
}
.metrics strong{display:block;font-size:34px;line-height:1.25;color:#02569b}
.metrics span{font-size:12px;color:#53677d;display:block}
.panel,.task{margin:0 0 18px}
.taskhead{display:flex;justify-content:space-between;gap:14px;align-items:flex-start;flex-wrap:wrap}
.chip{
  display:inline-block;
  font-size:12px;font-weight:650;
  color:#02569b;background:#edf6ff;
  border:1px solid #cce2f8;
  padding:3px 9px;border-radius:6px;white-space:nowrap;
}
.sev{
  display:inline-block;
  font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:.04em;
  padding:2px 8px;border-radius:5px;border:1px solid #c7d7e7;
  margin-right:6px;background:#f5f8fc;color:#16314b;
}
.sev-critical{background:#fdecef;border-color:#d9304f;color:#9f1239}
.sev-high{background:#fff3e6;border-color:#d97706;color:#9a3412}
.sev-medium{background:#eff6ff;border-color:#027dfd;color:#02569b}
.sev-low{background:#eef8ff;border-color:#13b9fd;color:#0369a1}
.sev-info{background:#f1f5f9;border-color:#94a3b8;color:#334155}
.path,pre,code{font:13px/1.6 ui-monospace,Menlo,Consolas,monospace;overflow-wrap:anywhere}
.path{color:#02569b;font-weight:600;margin:4px 0}
.muted{color:#52687e;font-size:13px}
button{
  font:inherit;cursor:pointer;
  border:1px solid #bcd6ee;border-radius:7px;
  padding:8px 13px;color:#02569b;background:#edf6ff;font-weight:600;
}
button:hover{background:#d9edff}
button:focus-visible,input:focus-visible,summary:focus-visible{
  outline:3px solid #13b9fd;outline-offset:2px;
}
.tablewrap{overflow-x:auto;margin:12px 0}
table{width:100%;border-collapse:collapse;font-size:13px;line-height:1.5}
th{text-align:left;font-weight:650;background:#edf4fa;color:#234d70}
td,th{padding:10px 12px;border-bottom:1px solid #e1e8ef;vertical-align:top;overflow-wrap:anywhere}
td{max-width:620px}
details{margin:10px 0;border-top:1px solid #e0e8ef;padding:10px 0}
summary{cursor:pointer;color:#02569b;font-weight:600;font-size:14px}
.detail{padding:8px 0}
pre{
  white-space:pre-wrap;
  background:#f2f7fc;
  padding:14px 15px;
  border:1px solid #d8e7f4;
  border-radius:8px;
  color:#163b5d;
  margin:8px 0;
  overflow:auto;
}
.twocol{display:grid;grid-template-columns:1fr 1fr;gap:16px}
.coveragebar{
  display:flex;height:12px;overflow:hidden;
  border-radius:20px;margin:16px 0;background:#e2e8f0;
}
.coveragebar i{display:block;height:100%}
.coveragebar i:nth-child(1){background:#02569b}
.coveragebar i:nth-child(2){background:#13b9fd}
.coveragebar i:nth-child(3){background:#cbd5e1}
input{
  width:100%;border:1px solid #c7d7e7;border-radius:8px;
  padding:10px 12px;font:inherit;margin:8px 0 14px;background:#ffffff;color:#16314b;
}
.tree{list-style:none;padding-left:18px;margin:4px 0}
.tree details{margin:0;padding:2px 0;border:0}
.tree li{font:13px/1.85 ui-monospace,Menlo,Consolas,monospace;overflow-wrap:anywhere}
.tree .muted{font:12px system-ui,-apple-system,sans-serif;color:#52687e}
.tree summary{font:600 13px/1.85 ui-monospace,Menlo,Consolas,monospace}
.tree li[hidden],tr[hidden],article[hidden]{display:none}
.sec-anchor{margin:0;padding:0;border:0;background:transparent}
footer{font-size:12px;color:#607387;padding:18px 0;border-top:1px solid #dce5ef;margin-top:24px}
@media(max-width:850px){
  .layout{display:block}
  aside{position:static;height:auto;border-right:0;border-bottom:1px solid #dce5ef;padding:10px}
  nav{display:flex;overflow-x:auto;gap:4px}
  nav button{width:auto;white-space:nowrap}
  aside small{display:none}
  main{padding:16px}
  .metrics{grid-template-columns:repeat(2,1fr)}
  .twocol{grid-template-columns:1fr}
  header{padding:0 16px}
  .header-note{font-size:11px}
  .panel,.task{padding:16px}
}
@media print{
  header,aside,button,input{display:none}
  .layout{display:block}
  main{padding:0;max-width:none}
  .view[hidden]{display:block}
  .panel,.task{break-inside:avoid}
}
''';

const reportJs = r'''
(() => {
  const views = [...document.querySelectorAll('.view')];
  const navButtons = [...document.querySelectorAll('aside nav button[data-go]')];
  function go(id) {
    if (!views.some(v => v.id === 'view-' + id)) id = 'overview';
    views.forEach(v => { v.hidden = v.id !== 'view-' + id; });
    navButtons.forEach(b => {
      const active = b.dataset.go === id;
      b.classList.toggle('active', active);
      if (active) b.setAttribute('aria-current', 'page');
      else b.removeAttribute('aria-current');
    });
    window.scrollTo(0, 0);
    if (location.hash !== '#' + id) {
      try { history.replaceState(null, '', '#' + id); } catch (_) {}
    }
  }
  document.addEventListener('click', e => {
    const b = e.target.closest('[data-go]');
    if (b) go(b.dataset.go);
  });
  window.addEventListener('hashchange', () => go(location.hash.slice(1)));
  go(location.hash.slice(1) || 'overview');

  const ts = document.querySelector('#task-search');
  function filterTasks() {
    if (!ts) return;
    const q = ts.value.toLowerCase().trim();
    let n = 0;
    document.querySelectorAll('#view-plan .task').forEach(t => {
      const show = !q || (t.dataset.search || '').includes(q);
      t.hidden = !show;
      if (show) n++;
    });
    const tc = document.querySelector('#task-count');
    if (tc) tc.textContent = n + ' review batches shown';
  }
  if (ts) {
    ts.addEventListener('input', filterTasks);
    filterTasks();
  }

  const rs = document.querySelector('#rule-search');
  if (rs) {
    rs.addEventListener('input', e => {
      const q = e.target.value.toLowerCase().trim();
      let shown = 0;
      document.querySelectorAll('.rules tbody tr').forEach(r => {
        const ok = !q || r.textContent.toLowerCase().includes(q);
        r.hidden = !ok;
        if (ok) shown++;
      });
      const rc = document.querySelector('#rule-count');
      if (rc) rc.textContent = shown + ' rules shown';
    });
  }

  const trs = document.querySelector('#tree-search');
  if (trs) {
    trs.addEventListener('input', e => {
      const q = e.target.value.toLowerCase().trim();
      document.querySelectorAll('.file-node').forEach(n => {
        n.hidden = !(!q || (n.dataset.file || '').toLowerCase().includes(q));
      });
    });
  }

  const ps = document.querySelector('#package-search');
  if (ps) {
    ps.addEventListener('input', e => {
      const q = e.target.value.toLowerCase().trim();
      document.querySelectorAll('#package-table tbody tr').forEach(r => {
        r.hidden = !(!q || r.textContent.toLowerCase().includes(q));
      });
    });
  }

  const cs = document.querySelector('#command-search');
  if (cs) {
    cs.addEventListener('input', e => {
      const q = e.target.value.toLowerCase().trim();
      document.querySelectorAll('#command-table tbody tr').forEach(r => {
        r.hidden = !(!q || r.textContent.toLowerCase().includes(q));
      });
    });
  }
})();
''';
