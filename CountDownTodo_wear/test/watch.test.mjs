import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const source = file => readFileSync(new URL('../entry/src/main/js/MainAbility/' + file, import.meta.url), 'utf8');
const model = (await import('data:text/javascript,' + encodeURIComponent(source('common/model.js')))).default;

test('local midnight, year boundary and past dates', () => {
    const dates = ['2026-12-30', '2027-01-01', '2026-12-31', 'bad'];
    const rows = model.events(dates.map(targetDate => ({targetDate})), new Date(2026, 11, 31, 23, 59));
    assert.deepEqual(rows.map(row => row.days), [0, 1, -1]);
});
test('course dates override weekly recurrence and end is exclusive', () => {
    const row = {weekday: 7, startTime: '09:00', endTime: '10:00'};
    const list = [row, {...row, date: '2026-12-14'}];
    const now = new Date(2026, 11, 13, 9);
    assert.deepEqual(model.courses(list, now, 0).map(x => x.status), ['上课中']);
    assert.equal(model.courses(list, now, 1).length, 1);
    now.setHours(10);
    assert.equal(model.courses(list, now, 0)[0].status, '已结束');
});
test('clock catches up and never becomes negative', () => {
    assert.equal(model.duration(model.remaining({end: 61001}, 1000)), '01:01');
    assert.equal(model.remaining({end: 1}, 1000), 0);
    assert.equal(model.remaining({end: 0, left: 90}, 1000), 90);
});
function page(name, snapshot, memory) {
    const js = source('pages/' + name + '/' + name + '.js').replace(/^import .*$/gm, '').replace('export default', 'return');
    const store = {
        read(key, fallback, ok) { ok(memory[key] ?? fallback); },
        write(key, value, ok) { memory[key] = structuredClone(value); ok(); }
    };
    const view = Function('model', 'snapshot', 'store', 'setInterval', 'data', js)(model, snapshot, store, () => 0, snapshot);
    return Object.assign(view, view.data);
}
test('todo completion and undo survive page recreation', () => {
    const memory = {};
    const open = () => {
        const view = page('todo', {todo: [{id: 'one', title: 'A'}]}, memory);
        view.onInit();
        return view;
    };
    open().toggle();
    assert.equal(open().status, '已完成');
    open().toggle();
    assert.equal(open().status, '待完成');
});
test('focus start, pause, resume, reset and mode selection', () => {
    const memory = {};
    const view = page('pomodoro', {}, memory);
    view.onShow();
    view.toggle();
    assert.equal(view.action, '暂停');
    view.toggle();
    assert.equal(memory.timer.end, 0);
    view.toggle();
    assert.ok(memory.timer.end > 0);
    view.next();
    view.prev();
    assert.equal(view.clock, '45:00');
});

test('unavailable storage still permits browsing and retry without overwriting records', () => {
    const snapshot = {todo: [{id: 'a', title: 'A'}, {id: 'b', title: 'B'}]};
    let request;
    const storage = {get(options) { request = options; }};
    const store = Function('storage', 'data', source('common/store.js')
        .replace(/^import .*$/gm, '').replace('export default', 'return'))(storage, {sample: true});
    const view = Function('model', 'snapshot', 'store', source('pages/todo/todo.js')
        .replace(/^import .*$/gm, '').replace('export default', 'return'))(model, snapshot, store);
    Object.assign(view, view.data);
    view.onInit();
    assert.equal(view.title, 'A');
    view.next();
    request.fail();
    assert.equal(view.title, 'B');
    assert.equal(view.action, '重试读取');
    view.toggle();
    request.success('{"id:b":true}');
    assert.equal(view.action, '撤销完成');
    view.prev();
    assert.equal(view.status, '待完成');
});

const createLink = Function(source('common/link.js').replace('export default', 'return'))();
function mockPhone(approve = true) {
    const sent = [];
    const s = 'a'.repeat(36);
    let listen;
    const link = createLink({
        subscribeMsg(options) { listen = options.success; },
        sendMsg(options) { sent.push(JSON.parse(options.message)); },
        unsubscribeMsg() {}
    });
    function receive(packet, bundleName = 'com.math_quiz.junpgle.com.math_quiz_app.debug') {
        listen({bundleName, message: JSON.stringify({s, ...packet})});
    }
    const body = JSON.stringify({todo: [{id: 'one', title: '真实待办'}], countdown: [], course: []});
    link.home = true;
    if (approve) {
        receive({t:'ask'});
        link.answer(true);
        sent.length = 0;
    }
    return {s, link, sent, receive, body};
}

test('only a complete ordered transfer replaces watch data and earns an ACK', () => {
    const {s, link, sent, receive, body} = mockPhone();
    const first = {t:'part', count:2, i:0, body:body.slice(0,12)};
    const last = {t:'part', count:2, i:1, body:body.slice(12)};
    receive(first, 'wrong.app');
    receive(last);
    assert.equal(link.snapshot, null);
    receive(first);
    receive({...last, s:'b'.repeat(36)});
    assert.equal(sent.length, 0);
    receive(last);
    assert.deepEqual(sent, [{t:'ack',s}]);
    receive(first);
    assert.equal(link.snapshot.todo[0].title, '真实待办');
});

test('phone todo UI waits for matching acknowledgement and preserves state on rejection', () => {
    const {link, sent, receive, body} = mockPhone();
    receive({t:'part', i:0, count:1, body});
    const view = page('todo',{todo:[]},{});
    view.$app = {$def:{link}};
    view.onInit();
    assert.equal(view.title, '真实待办');
    view.toggle();
    assert.equal(sent[1].done, true);
    receive({t:'result',n:2,ok:true});
    assert.equal(view.busy,true);
    receive({t:'result',n:1,ok:false});
    assert.equal(view.action,'完成');
    view.toggle();
    receive({t:'result',n:2,ok:true});
    assert.equal(view.status,'已完成');
    view.toggle();
    assert.equal(sent[3].done,false);
    receive({t:'result',n:3,ok:true});
    assert.equal(view.status,'待完成');
});

test('phone focus handles paused countdown and count up', () => {
    assert.equal(model.phoneClock({end:70000,paused:true,at:10000},20000),'01:00');
    assert.equal(model.phoneClock({up:true,start:5000},70000),'01:05');
});

test('home shows phone state and compact countdown without leaking sample counts', () => {
    const view = page('index', {todo:[], countdown:[], course:[], sample:true}, {});
    const snapshot = {todo:[{id:'one'}], countdown:[{targetDate:Date.now()}], course:[],
        focus:{paused:true}, received:Date.now()};
    view.$app = {link:{snapshot, status:'手机数据'}};
    view.onShow();
    assert.equal(view.timer,'已暂停');
    assert.equal(view.nearest,'今天');
    assert.equal(view.pending,'1 项');
    assert.match(view.source,/同步于/);
    view.onHide();
});

test('incoming snapshot replaces open todo, including empty list and late teardown', () => {
    const {link, receive, body} = mockPhone();
    const view = page('todo',{todo:[{id:'local',title:'示例'}]},{});
    view.$app = {link};
    view.onInit();
    view.onShow();
    receive({t:'part', i:0, count:1, body});
    assert.equal(view.title,'真实待办');
    receive({t:'ask',s:'b'.repeat(36)});
    link.answer(true);
    receive({t:'part', s:'b'.repeat(36), i:0, count:1, body:'{"todo":[],"countdown":[],"course":[]}'});
    assert.equal(view.title,'暂无待办');
    assert.equal(view.action,'');
    const next = () => {};
    link.onSnapshot = next;
    view.onDestroy();
    assert.equal(link.onSnapshot,next);
});

test('countdown drops stale labels when phone clears events', () => {
    const view = page('countdown',{countdown:[{title:'旧日期',targetDate:Date.now()}]},{});
    const link = {};
    view.$app = {link};
    view.onShow();
    assert.equal(view.label,'就是今天');
    link.snapshot = {countdown:[]};
    link.onSnapshot(link.snapshot);
    assert.equal(view.label,'');
    assert.equal(view.date,'');
    view.onHide();
    assert.equal(link.onSnapshot,null);
});

test('course view skips ended courses on entry and allows browsing back', () => {
    const weekday = new Date().getDay() || 7;
    const view = page('course',{course:[
        {weekday,name:'旧课',startTime:'00:00',endTime:'00:00'},
        {weekday,name:'下一课',startTime:'23:59',endTime:'24:00'}
    ]},{});
    view.onShow();
    assert.equal(view.title,'下一课');
    view.prev();
    assert.equal(view.title,'旧课');
    view.onHide();
});

test('remote focus can be refreshed and return to local timer after expiry', () => {
    const view = page('pomodoro',{},{});
    const link = {};
    view.$app = {link};
    view.onShow();
    link.snapshot = {focus:{end:Date.now()-1000}};
    link.onSnapshot(link.snapshot);
    assert.equal(view.info,'本轮结束');
    view.toggle();
    assert.equal(view.clock,'25:00');
    assert.equal(view.action,'开始');
    view.onDestroy();
});

test('home asks before receiving and can clear a one-time snapshot', () => {
    const {link, sent, receive, body} = mockPhone(false);
    const view = page('index', {todo:[], countdown:[], course:[], sample:true}, {});
    view.$app = {link};
    const part = {t:'part', i:0, count:1, body};
    view.onShow();
    try {
        receive(part);
        assert.equal(link.snapshot,null);
        receive({t:'ask'});
        view.refresh();
        assert.equal(view.asking,true);
        view.deny();
        assert.equal(sent[0].allow,false);
        receive(part);
        assert.equal(link.snapshot,null);
        receive({t:'ask'});
        view.refresh();
        view.allow();
        assert.equal(sent[1].allow,true);
        receive({...part,s:'c'.repeat(36)});
        receive(part,'com.math_quiz.junpgle.com.math_quiz_app');
        assert.equal(link.snapshot,null);
        receive(part);
        view.refresh();
        assert.equal(view.pending,'1 项');
        view.manage();
        assert.equal(view.clearing,true);
        view.erase();
        receive(part);
        assert.equal(link.snapshot,null);
        assert.equal(view.source,'示例数据');
        assert.equal(view.pending,'暂无待办');
    } finally { view.onHide(); }
});

test('hidden home and expired requests deny access', () => {
    const {link, sent, receive, body} = mockPhone(false);
    link.home = false;
    receive({t:'ask'});
    assert.equal(sent[0].allow,false);
    link.home = true;
    receive({t:'ask'});
    const now = Date.now;
    try {
        Date.now = () => now() + 41000;
        link.tick();
        assert.equal(link.asking,false);
        assert.equal(sent[1].allow,false);
        receive({t:'part',i:0,count:1,body});
        assert.equal(link.snapshot,null);
    } finally { Date.now = now; }
});

test('pomodoro ignores late local write failure after switching to remote focus', () => {
    let writeFail;
    const store = {
        read(key, fallback, ok) { ok(fallback); },
        write(key, value, ok, fail) { writeFail = fail; }
    };
    const js = source('pages/pomodoro/pomodoro.js').replace(/^import .*$/gm, '').replace('export default', 'return');
    const view = Object.assign({}, Function('model', 'store', 'setInterval', js)(model, store, () => 0));
    Object.assign(view, view.data);
    const link = {};
    view.$app = {link};
    view.onShow();
    view.toggle();
    link.snapshot = {focus: {end: Date.now() + 60000}};
    link.onSnapshot(link.snapshot);
    assert.equal(view.counter, '手机计时');
    writeFail();
    assert.equal(view.busy, true);
    assert.equal(view.counter, '手机计时');
    view.onDestroy();
});

test('store.write handles synchronous throw and duplicate callbacks safely', () => {
    const storeJs = source('common/store.js').replace(/^import .*$/gm, '').replace('export default', 'return');
    let calls = 0;
    const throwingStorage = {
        set() { throw new Error('disk full'); }
    };
    const store1 = Function('storage', 'data', storeJs)(throwingStorage, {sample: true});
    store1.write('todos', {'id:1': true}, () => {}, () => { calls++; });
    assert.equal(calls, 1);

    let successCalls = 0;
    let failCalls = 0;
    const dupStorage = {
        set(opts) {
            opts.success();
            opts.success();
            opts.fail();
        }
    };
    const store2 = Function('storage', 'data', storeJs)(dupStorage, {sample: true});
    store2.write('todos', {'id:1': true}, () => { successCalls++; }, () => { failCalls++; });
    assert.equal(successCalls, 1);
    assert.equal(failCalls, 0);
});
