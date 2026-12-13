import router from '@system.router';
import snapshot from '../../common/data.js';
import model from '../../common/model.js';

let interval;
export default {
    data: {index: 0, title: '', label: '', date: '', counter: '', action: '回到首项'},
    onShow() {
        model.observe(this, () => this.first());
        this.move(0);
        clearInterval(interval);
        interval = setInterval(() => this.move(0), 30000);
    },
    onHide() { model.detach(this); clearInterval(interval); },
    onDestroy() { model.detach(this); clearInterval(interval); },
    move(step) {
        const link = model.watchLink(this);
        const source = link && link.snapshot ? link.snapshot : snapshot;
        const rows = model.events(source.countdown, new Date());
        if (!rows.length) {
            this.label = this.date = this.counter = this.action = '';
            this.title = '暂无倒计时';
            return;
        }
        this.index = (this.index + step + rows.length) % rows.length;
        this.action = this.index ? '回到首项' : '下一项';
        this.counter = (this.index + 1) + ' / ' + rows.length;
        const item = rows[this.index];
        this.title = item.title;
        this.label = item.label;
        this.date = item.date;
    },
    prev() { this.move(-1); },
    next() { this.move(1); },
    jump() { if (this.index) this.first(); else this.next(); },
    first() { this.index = 0; this.move(0); },
    home() { router.replace({uri: 'pages/index/index'}); }
};
