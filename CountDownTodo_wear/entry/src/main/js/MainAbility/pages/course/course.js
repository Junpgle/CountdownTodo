import router from '@system.router';
import snapshot from '../../common/data.js';
import model from '../../common/model.js';

let interval;
export default {
    data: {offset: 0, index: 0, counter: '', title: '', time: '', detail: '', status: '', action: '换日'},
    onShow() {
        this.move(0);
        clearInterval(interval);
        interval = setInterval(() => this.move(0), 30000);
    },
    onHide() { clearInterval(interval); },
    onDestroy() { clearInterval(interval); },
    move(step) {
        const now = new Date();
        const link = model.watchLink(this);
        const source = link && link.snapshot ? link.snapshot : snapshot;
        const rows = model.courses(source.course, now, this.offset);
        const date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + this.offset);
        this.index = rows.length ? (this.index + step + rows.length) % rows.length : 0;
        const row = rows[this.index];
        this.counter = (this.offset ? model.dateLabel(date) : '今天') +
            (row ? '   ' + (this.index + 1) + '/' + rows.length : '');
        this.status = row && !this.offset ? row.status : '';
        this.title = row ? row.title : '当天无课';
        this.time = row ? row.time : '';
        this.detail = row ? row.detail : '';
        this.action = this.offset === 6 ? '回到今天' : '下一天';
    },
    changeDay() {
        this.offset = (this.offset + 1) % 7;
        this.index = 0;
        this.move(0);
    },
    prev() { this.move(-1); },
    next() { this.move(1); },
    home() { router.replace({uri: 'pages/index/index'}); }
};
