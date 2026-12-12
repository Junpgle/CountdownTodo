import router from '@system.router';
import snapshot from '../../common/data.js';
import model from '../../common/model.js';
import store from '../../common/store.js';

let changes;
let rows;
let link;
export default {
    data: {index: 0, counter: '', status: '', title: '读取中', note: '', due: '', action: '', busy: false, ready: false},
    onInit() {
        changes = {};
        link = model.watchLink(this);
        rows = link && link.snapshot ? link.snapshot.todo : snapshot.todo;
        if (link && link.snapshot) {
            this.ready = true;
            this.showItem();
            return;
        }
        this.showItem();
        this.loadChanges();
    },
    loadChanges() {
        this.action = '读取中';
        store.read('todos', {}, value => {
            changes = value;
            this.ready = true;
            this.showItem();
        }, () => {
            this.action = '重试读取';
            this.status = '完成记录不可用';
        });
    },
    showItem() {
        const row = rows[this.index];
        if (!row) {
            this.title = '暂无待办';
            return;
        }
        const done = model.done(row, changes);
        this.counter = (this.index + 1) + ' / ' + rows.length;
        this.title = row.title;
        if (this.ready) this.status = done ? '已完成' : '待完成';
        this.note = row.description || '';
        const end = new Date(row.endDate);
        this.due = row.endDate && !isNaN(end.getTime()) ?
            '截止 ' + model.dateLabel(end) + ' ' + model.clock(end) : '';
        if (this.ready) this.action = done ? '撤销完成' : '完成';
    },
    toggle() {
        if (this.busy || !rows.length) return;
        if (!this.ready) {
            if (this.action === '重试读取') this.loadChanges();
            return;
        }
        const row = rows[this.index];
        const key = 'id:' + row.id;
        const old = model.done(row, changes);
        if (link && link.snapshot) {
            if (rows !== link.snapshot.todo) {
                this.status = '数据已变，请重新进入';
                return;
            }
            this.busy = true;
            this.status = '等待手机确认';
            link.change(row, !old, ok => {
                this.busy = false;
                if (ok) this.showItem();
                else this.status = '未确认，请重新同步';
            });
            return;
        }
        changes[key] = !old;
        this.busy = true;
        store.write('todos', changes, () => {
            this.busy = false;
            this.showItem();
        }, () => {
            changes[key] = old;
            this.busy = false;
            this.status = '保存失败，请重试';
        });
    },
    move(step) {
        if (!rows.length || this.busy) return;
        this.index = (this.index + step + rows.length) % rows.length;
        this.showItem();
    },
    prev() { this.move(-1); },
    next() { this.move(1); },
    home() { if (this.busy) return; router.replace({uri: 'pages/index/index'}); }
};
