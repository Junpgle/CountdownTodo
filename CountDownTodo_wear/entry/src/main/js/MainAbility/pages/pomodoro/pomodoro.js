import router from '@system.router';
import model from '../../common/model.js';
import store from '../../common/store.js';

let interval;
let timer;
let remote;
const minutes = [25, 45, 5, 15];

function reset(mode) {
    return {mode: mode, end: 0, left: minutes[mode] * 60};
}

export default {
    data: {counter: '本地计时', clock: '--:--', phase: '', info: '', action: '', busy: true},
    onShow() {
        model.observe(this, () => this.loadTimer());
        this.loadTimer();
    },
    loadTimer(localOnly) {
        const link = model.watchLink(this);
        remote = !localOnly && link && link.snapshot && link.snapshot.focus;
        if (remote) {
            this.busy = true;
            this.tick();
            clearInterval(interval);
            interval = setInterval(() => this.tick(), 1000);
            return;
        }
        this.counter = '本地计时';
        this.busy = true;
        store.read('timer', reset(0), value => {
            if (remote) return;
            timer = value;
            this.busy = false;
            this.tick();
        }, () => { if (!remote) this.info = '读取失败'; });
        clearInterval(interval);
        interval = setInterval(() => this.tick(), 1000);
    },
    onHide() { model.detach(this); clearInterval(interval); },
    onDestroy() { model.detach(this); clearInterval(interval); },
    tick() {
        if (remote) {
            this.counter = '手机计时';
            this.phase = remote.rest ? '休息' : '专注';
            this.clock = model.phoneClock(remote, Date.now());
            this.info = remote.title || '自由专注';
            this.action = remote.paused ? '已暂停' : '仅查看';
            if (!remote.up && !remote.paused && remote.end <= Date.now()) {
                this.info = '本轮结束';
                this.action = '本地计时';
            }
            return;
        }
        if (this.busy) return;
        const left = model.remaining(timer, Date.now());
        this.clock = model.duration(left);
        this.phase = (timer.mode < 2 ? '专注' : '休息') + '  ·  ' + minutes[timer.mode] + ' 分钟';
        this.action = !left ? '下一轮' : timer.end ? '暂停' :
            left === minutes[timer.mode] * 60 ? '开始' : '继续';
        this.info = !left ? '本轮结束' : timer.end ? '计时中' : this.action === '继续' ? '已暂停' : '准备就绪';
    },
    save(value) {
        this.busy = true;
        store.write('timer', value, () => {
            if (remote) return;
            timer = value;
            this.busy = false;
            this.counter = '本地计时';
            this.tick();
        }, () => {
            if (remote) return;
            this.busy = false;
            this.counter = '保存失败';
        });
    },
    toggle() {
        if (remote && this.action === '本地计时') {
            this.loadTimer(true);
            return;
        }
        if (this.busy) return;
        const now = Date.now();
        const left = model.remaining(timer, now);
        if (!left) {
            this.save(reset(timer.mode < 2 ? 2 : 0));
            return;
        }
        this.save({mode: timer.mode, left: left, end: timer.end ? 0 : now + left * 1000});
    },
    prev() {
        if (this.busy) return;
        if (timer.end && timer.end > Date.now()) {
            this.counter = '请先暂停';
            return;
        }
        this.save(reset((timer.mode + 1) % minutes.length));
    },
    next() { if (!this.busy) this.save(reset(timer.mode)); },
    home() { router.replace({uri: 'pages/index/index'}); }
};
