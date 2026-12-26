function two(n) {
    return n < 10 ? '0' + n : '' + n;
}

function clock(d) {
    return two(d.getHours()) + ':' + two(d.getMinutes());
}

function dateKey(d) {
    return d.getFullYear() + '-' + two(d.getMonth() + 1) + '-' + two(d.getDate());
}

function dateLabel(d) {
    return (d.getMonth() + 1) + '月' + d.getDate() + '日  周' + '日一二三四五六'.charAt(d.getDay());
}

function events(rows, now) {
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const result = [];
    rows.forEach(row => {
        const raw = row.targetDate || row.target_time;
        let d = new Date(raw);
        if (typeof raw === 'string' && raw.length === 10 && raw.charAt(4) === '-') {
            const parts = raw.split('-');
            d = new Date(+parts[0], parts[1] - 1, +parts[2]);
        }
        if (isNaN(d.getTime())) return;
        d.setHours(0, 0, 0, 0);
        const days = Math.round((d.getTime() - today.getTime()) / 86400000);
        result.push({title: row.title, date: dateKey(d), days: days,
            label: days === 0 ? '就是今天' : (days > 0 ? '还有 ' : '已过 ') + Math.abs(days) + ' 天'});
    });
    return result.sort((a, b) => {
        if ((a.days < 0) !== (b.days < 0)) return a.days < 0 ? 1 : -1;
        return Math.abs(a.days) - Math.abs(b.days);
    });
}

function courses(rows, now, offset) {
    const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
    const key = dateKey(day);
    const time = clock(now);
    const items = rows.filter(row => row.date ? row.date === key : +row.weekday === (day.getDay() || 7));
    items.sort((a, b) => a.startTime < b.startTime ? -1 : a.startTime === b.startTime ? 0 : 1);
    return items.map(row => ({
        title: row.name, time: row.startTime + ' – ' + row.endTime,
        detail: (row.location || '') + '  ' + (row.teacher || ''),
        status: offset ? dateLabel(day) : time < row.startTime ? '未开始' : time < row.endTime ? '上课中' : '已结束'
    }));
}

function remaining(timer, now) {
    return timer.end ? Math.max(0, Math.ceil((timer.end - now) / 1000)) : timer.left;
}

function duration(seconds) {
    return two(Math.floor(seconds / 60)) + ':' + two(seconds % 60);
}

function done(row, changes) {
    const value = changes['id:' + row.id];
    return value === undefined ? row.status === 'done' : value;
}

function phoneClock(focus, now) {
    const at = focus.paused ? focus.at : now;
    const seconds = focus.up ? Math.floor((at - focus.start) / 1000) : Math.ceil((focus.end - at) / 1000);
    return duration(Math.max(0, seconds));
}

function watchLink(page) {
    const app = page.$app || (typeof getApp === 'function' ? getApp() : null);
    return app && (app.link || (app.$def && app.$def.link));
}

// Only the visible page observes phone transfers. Ignore late teardown of a replaced page.
function observe(page, refresh) {
    const link = watchLink(page);
    if (!link) return;
    page.snapshotListener = refresh;
    link.onSnapshot = refresh;
}

function detach(page) {
    const link = watchLink(page);
    if (link && link.onSnapshot === page.snapshotListener) link.onSnapshot = null;
}

export default {observe, detach, watchLink, phoneClock, clock, dateLabel, events, courses, remaining, duration, done};
