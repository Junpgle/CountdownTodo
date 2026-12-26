// Approximate the Lite layout in a browser with only the bundled demo fixture.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
const read = path => readFileSync(new URL('../entry/src/main/js/MainAbility/' + path, import.meta.url), 'utf8');
const moduleBody = path => read(path).replace(/^import .*$/gm, '').replace('export default', 'return');
const pages = {};
for (const name of ['index', 'todo', 'countdown', 'course', 'pomodoro']) {
    const file = 'pages/' + name + '/' + name;
    pages[name] = {
        css: read(file + '.css').replace(/^@import .*$/m, ''),
        html: read(file + '.hml').replace(/onclick="(\w+)"/g, 'data-click="$1"'),
        code: moduleBody(file + '.js')
    };
}
const html = `<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>CountDownTodo · 圆屏预览</title>
<style>
body {margin:0;background:#101318;color:#ced7e0;display:grid;min-height:100vh;place-content:center;justify-items:center;font-family:system-ui}
main {width:466px;height:466px;overflow:hidden;border-radius:50%;box-shadow:0 0 0 6px #323940,0 0 0 9px #555e66}
div,text {display:flex;flex-shrink:0;box-sizing:border-box}
text {align-items:center;justify-content:center;white-space:nowrap;overflow:hidden}
[data-click]{cursor:pointer;user-select:none}
[data-click]:active{filter:brightness(1.5)}
p {margin:32px 0;font-size:16px;color:#a1aebf}
${read('common/base.css')}
</style><style id="style"></style>
<p>CountDownTodo · 圆屏交互预览</p><main></main><p>示例数据 · 点击卡片体验</p>
<script>
const pages = ${JSON.stringify(pages)};
const model = (()=>{${moduleBody('common/model.js')}})();
const snapshot = ((snapshot)=>{${moduleBody('common/data.js')}})(null);
const memory = {};
const store = {
    read(key, fallback, ok) { ok(memory[key] ?? fallback); },
    write(key, value, ok) { memory[key] = structuredClone(value); ok(); }
};
const router = {replace({uri}) { show(uri.split('/')[1]); }};
const main = document.querySelector('main');
let view, bindings;
function draw() {
    if (view.asking !== undefined) {
        const panels = main.querySelectorAll('[if]');
        [!view.asking && !view.clearing, view.asking, view.clearing].forEach((visible, i) => {
            panels[i].style.display = visible ? 'flex' : 'none';
        });
    }
    for (const [el,key] of bindings) el.textContent = view[key];
}
function show(name) {
    if(view && view.onHide) view.onHide();
    const page = pages[name];
    document.querySelector('#style').textContent = page.css;
    main.innerHTML = page.html;
    view = Function('model','snapshot','data','router','store',page.code)(model,snapshot,snapshot,router,store);
    Object.assign(view,view.data);
    bindings = [...main.querySelectorAll('text')].filter(el=>el.textContent.startsWith('{{')).map(el=>[el,el.textContent.slice(2,-2)]);
    main.querySelectorAll('[data-click]').forEach(el=>el.onclick=()=>{view[el.dataset.click]();draw()});
    if(view.onInit) view.onInit();
    if(view.onShow) view.onShow();
    draw();
}
show('index');
setInterval(draw,500);
function resize(){document.body.style.zoom=Math.min(1,innerWidth/510,innerHeight/680)}
window.onresize=resize;
resize();
</script></html>`;
mkdirSync(new URL('../build/', import.meta.url), {recursive:true});
writeFileSync(new URL('../build/preview.html', import.meta.url), html);
