import router from '@system.router';
import data from '../../common/data.js';
import model from '../../common/model.js';
import store from '../../common/store.js';

let interval;
let timer;
let active;
export default {
    data: {
        date: '', time: '', pending: '…', nearest: '', next: '', timer: '25:00',
        source: data.sample ? '示例数据' : '本地数据'
    },
    updatePending(changes) {
        const count = data.todo.filter(item => !model.done(item, changes)).length;
        this.pending = count ? count + ' 项' : data.todo.length ? '全部完成' : '暂无待办';
    },
    onShow() {
        active = null;
        this.updatePending({});
        store.read('todos', {}, changes => { if (!active) this.updatePending(changes); }, () => {
            if (!active) this.pending = data.todo.length + ' 项总计';
        });
        timer = null;
        store.read('timer', null, value => {
            timer = value;
            this.refresh();
        }, () => { if (!active) this.timer = '读取失败'; });
        this.refresh();
        clearInterval(interval);
        interval = setInterval(() => this.refresh(), 1000);
    },
    onHide() { clearInterval(interval); },
    onDestroy() { clearInterval(interval); },
    refresh() {
        const now = new Date();
        const link = model.watchLink(this);
        if (link && link.snapshot) {
            this.source = link.status;
            if (active !== link.snapshot) {
                active = link.snapshot;
                this.time = '';
                this.timer = '25:00';
                const count = active.todo.filter(row => row.status !== 'done').length;
                this.pending = count ? count + ' 项' : active.todo.length ? '全部完成' : '暂无待办';
            }
        }
        const source = active || data;
        if (active && active.focus) {
            this.timer = model.phoneClock(active.focus, now.getTime());
        } else if (timer) {
            const left = model.remaining(timer, now.getTime());
            this.timer = left ? model.duration(left) : '已结束';
        }
        if (this.time === model.clock(now) && this.date === model.dateLabel(now)) return;
        this.time = model.clock(now);
        this.date = model.dateLabel(now);
        const event = model.events(source.countdown, now)[0];
        this.nearest = event ? event.label : '暂无日期';
        const list = model.courses(source.course, now, 0);
        const next = list.filter(item => item.status !== '已结束')[0];
        this.next = next ? (next.status === '上课中' ? next.status : next.time.slice(0, 5)) :
            (list.length ? '已下课' : '今日无课');
    },
    todo() { router.replace({uri: 'pages/todo/todo'}); },
    countdown() { router.replace({uri: 'pages/countdown/countdown'}); },
    course() { router.replace({uri: 'pages/course/course'}); },
    focus() { router.replace({uri: 'pages/pomodoro/pomodoro'}); }
};
