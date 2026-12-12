import { readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

const path = process.argv[2];
if (!path) throw Error('请指定 JSON 文件或 --demo');
let snapshot = null;
if (path !== '--demo') {
    const raw = JSON.parse(readFileSync(path, 'utf8'));
    const ids = new Set();
    const todo = (raw.todo || []).map(({id, title, description, status, endDate}) => {
        if (id == null || !title || ids.has(String(id))) throw Error('请检查待办 ID 和标题');
        ids.add(String(id));
        return {id, title, description, status, endDate};
    });
    const countdown = (raw.countdown || []).map(({title, targetDate, target_time}) => {
        const date = targetDate ?? target_time;
        if (!title || date == null || isNaN(new Date(date))) throw Error('请检查倒计时标题与日期');
        return {title, targetDate: date};
    });
    const course = (raw.course || []).map(({name, weekday, date, startTime, endTime, location, teacher}) => {
        const time = /^([01]\d|2[0-3]):[0-5]\d$/;
        if (!name || !(date || (weekday >= 1 && weekday <= 7)) ||
            !time.test(startTime) || !time.test(endTime)) throw Error('请检查课程日期和时间');
        return {name, weekday, date, startTime, endTime, location, teacher};
    });
    snapshot = {todo, countdown, course};
    snapshot.revision = createHash('sha256').update(JSON.stringify(snapshot)).digest('hex').slice(0, 12);
}
writeFileSync(new URL('../entry/src/main/js/MainAbility/common/local.js', import.meta.url),
    'export default ' + JSON.stringify(snapshot) + ';\n');
