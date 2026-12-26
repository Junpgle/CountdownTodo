// Local fixture. The optional build-time export replaces this module's data.
import snapshot from './local.js';

function day(offset) {
    const d = new Date();
    d.setDate(d.getDate() + offset);
    return d;
}

export default snapshot || {
    sample: true,
    todo: [
        {id: 'a', title: '复习高等数学', description: '第 5 章 · 习题 1–10'},
        {id: 'b', title: '整理实验报告', description: '补充数据和结论'},
        {id: 'c', title: '背英语单词', description: 'Unit 8', status: 'done'}
    ],
    countdown: [
        {title: '课程汇报', targetDate: day(3).getTime()},
        {title: '期末考试', targetDate: day(16).getTime()},
        {title: '假期出发', targetDate: day(24).getTime()}
    ],
    course: [
        {weekday: day(0).getDay() || 7, name: '高等数学', startTime: '08:00', endTime: '09:40', location: '教 A-301', teacher: '张老师'},
        {weekday: day(0).getDay() || 7, name: '大学英语', startTime: '14:00', endTime: '15:40', location: '教 B-205', teacher: '李老师'},
        {weekday: day(1).getDay() || 7, name: '大学物理', startTime: '10:00', endTime: '11:40', location: '理 C-102'}
    ]
};
