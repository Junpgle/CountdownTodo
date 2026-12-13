// Keep phone data in the application session, separate from the offline fixture.
const phone = 'com.math_quiz.junpgle.com.math_quiz_app';

function createLink(api) {
    let transfer = null;
    let request = null;
    let allowed = null;
    function matches(ticket, event, msg) {
        return ticket && ticket.s === msg.s && ticket.event.bundleName === event.bundleName &&
            ticket.event.deviceId === event.deviceId && ticket.event.abilityName === event.abilityName;
    }
    let peer = null;
    let pending = null;
    let sequence = 0;
    function send(packet, fail, target) {
        const recipient = target || peer;
        try {
            api.sendMsg({
                bundleName: recipient.bundleName, deviceId: recipient.deviceId || '',
                abilityName: recipient.abilityName || '', message: JSON.stringify(packet),
                success() {}, fail: fail
            });
        } catch (e) {
            fail();
        }
    }
    function settle(ok) {
        if (!pending) return;
        const task = pending;
        pending = null;
        clearTimeout(task.timeout);
        if (ok) task.row.status = task.done ? 'done' : 'undone';
        task.finish(ok);
    }
    const link = {
        snapshot: null,
        onSnapshot: null,
        status: '',
        home: false,
        asking: false,
        answer(allow) {
            if (!request) return;
            const ticket = request;
            request = null;
            link.asking = false;
            allow = allow && Date.now() < ticket.until;
            if (allow) {
                allowed = ticket;
                allowed.until = Date.now() + 60000;
            }
            send({t:'permission', s:ticket.s, allow:allow}, () => {
                if (allowed === ticket) allowed = null;
                link.status = '授权回复失败';
            }, ticket.event);
        },
        tick() {
            if (request && Date.now() >= request.until) link.answer(false);
            if (allowed && Date.now() >= allowed.until) {
                allowed = null;
                transfer = null;
            }
        },
        clear() {
            link.answer(false);
            allowed = null;
            transfer = null;
            settle(false);
            peer = null;
            link.snapshot = null;
            link.status = '';
        },
        receive(event) {
            if (!event || (event.bundleName !== phone && event.bundleName !== phone + '.debug')) return;
            let msg;
            try { msg = JSON.parse(event.message); } catch (e) { return; }
            if (!msg || typeof msg.s !== 'string' || msg.s.length !== 36) return;
            link.tick();
            if (msg.t === 'ask') {
                if (matches(request, event, msg) || matches(allowed, event, msg)) return;
                if (!link.home || request || pending) {
                    send({t:'permission', s:msg.s, allow:false}, () => {}, event);
                    return;
                }
                transfer = null;
                allowed = null;
                request = {event:event, s:msg.s, until:Date.now() + 40000};
                link.asking = true;
                return;
            }
            if (msg.t === 'result') {
                if (pending && peer.bundleName === event.bundleName &&
                    msg.s === link.snapshot.session && msg.n === sequence) settle(msg.ok === true);
                return;
            }
            if (msg.t !== 'part' || !matches(allowed, event, msg) || typeof msg.body !== 'string' || msg.body.length > 850 ||
                !(msg.count > 0 && msg.count <= 64 && msg.count % 1 === 0) ||
                !(msg.i >= 0 && msg.i < msg.count && msg.i % 1 === 0)) return;
            if (msg.i === 0) {
                transfer = {s: msg.s, name: event.bundleName, count: msg.count, parts: []};
            }
            if (!transfer || transfer.name !== event.bundleName || transfer.s !== msg.s ||
                transfer.count !== msg.count || msg.i !== transfer.parts.length) return;
            transfer.parts.push(msg.body);
            if (transfer.parts.length < msg.count) return;
            let data;
            try { data = JSON.parse(transfer.parts.join('')); } catch (e) { transfer = null; return; }
            transfer = null;
            if (!data || !Array.isArray(data.todo) || !Array.isArray(data.course) ||
                !Array.isArray(data.countdown)) return;
            settle(false);
            allowed = null;
            data.session = msg.s;
            link.snapshot = data;
            peer = event;
            link.status = '手机数据';
            data.received = Date.now();
            send({t: 'ack', s: msg.s}, () => { link.status = '回执发送失败'; });
            if (link.onSnapshot) link.onSnapshot(data);
        },
        change(row, done, finish) {
            if (!peer || pending) { finish(false); return; }
            const n = ++sequence;
            pending = {row: row, done: done, finish: finish, timeout: setTimeout(() => settle(false), 10000)};
            send({t: 'set', s: link.snapshot.session, id: row.id, done: done, n: n},
                () => { if (sequence === n) settle(false); });
        },
        stop() {
            link.clear();
            api.unsubscribeMsg();
        }
    };
    api.subscribeMsg({success: link.receive, fail() { link.status = '通信不可用'; }});
    return link;
}

export default createLink;
