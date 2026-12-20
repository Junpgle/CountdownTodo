import storage from '@system.storage';
import data from './data.js';

const prefix = data.sample ? 'demo_' : 'local_' + data.revision + '_';

function read(key, fallback, callback, error) {
    let settled = false;
    function fail() {
        if (settled) return;
        settled = true;
        clearTimeout(timeout);
        error();
    }
    const timeout = setTimeout(fail, 2500);
    function success(value) {
        if (settled) return;
        let state = fallback;
        try {
            if (value) state = typeof value === 'string' ? JSON.parse(value) : value;
        } catch (e) {
            fail();
            return;
        }
        if (key === 'todos' && (!state || typeof state !== 'object' || Array.isArray(state))) {
            fail();
            return;
        }
        settled = true;
        clearTimeout(timeout);
        callback(state);
    }
    try {
        storage.get({key: prefix + key, default: JSON.stringify(fallback), success: success, fail: fail});
    } catch (e) {
        if (settled) throw e;
        fail();
    }
}

function write(key, state, success, fail) {
    let settled = false;
    function onFail() {
        if (settled) return;
        settled = true;
        clearTimeout(timeout);
        if (fail) fail();
    }
    function onSuccess() {
        if (settled) return;
        settled = true;
        clearTimeout(timeout);
        if (success) success();
    }
    const timeout = setTimeout(onFail, 2500);
    try {
        storage.set({key: prefix + key, value: JSON.stringify(state), success: onSuccess, fail: onFail});
    } catch (e) {
        if (settled) throw e;
        onFail();
    }
}

export default {read, write};
