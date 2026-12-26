import 'dart:convert';

/// 注入到华为训练营 WebView 的请求头捕获脚本。
///
/// 仅拦截发往 `hihealthbase-drcn.things.dbankcloud.cn/healthrunninggroup/v1/*`
/// 且返回 HTTP 200 的请求，提取 `authorization` / `x-client-id` / `x-version`
/// 后通过 `CdtHuaweiCapture` JavaScriptChannel 回传给 Dart。
///
/// 脚本幂等（通过 `window.__cdtHtcHooked` 防止重复注入），不读取密码框或表单。
const String htcCaptureChannelName = 'CdtHuaweiCapture';

const String htcCaptureScript = r'''
(function() {
  if (window.__cdtHtcHooked) return;
  window.__cdtHtcHooked = true;

  var TARGET_HOST = "hihealthbase-drcn.things.dbankcloud.cn";
  var TARGET_PREFIX = "/healthrunninggroup/v1/";
  var ALLOWED = { "authorization": true, "x-client-id": true, "x-version": true };

  function isTarget(rawUrl) {
    try {
      var u = new URL(rawUrl, location.href);
      return u.protocol === "https:" &&
             u.hostname === TARGET_HOST &&
             u.pathname.indexOf(TARGET_PREFIX) === 0;
    } catch (e) {
      return false;
    }
  }

  function normalizeHeaders(input) {
    var out = {};
    if (!input) return out;
    try {
      if (typeof Headers !== "undefined" && input instanceof Headers) {
        input.forEach(function(v, k) {
          var lk = String(k).toLowerCase();
          if (ALLOWED[lk] && v) out[lk] = String(v);
        });
      } else if (Array.isArray(input)) {
        for (var i = 0; i < input.length; i++) {
          var pair = input[i];
          if (pair && pair.length >= 2) {
            var lk = String(pair[0]).toLowerCase();
            if (ALLOWED[lk] && pair[1]) out[lk] = String(pair[1]);
          }
        }
      } else if (typeof input === "object") {
        var keys = Object.keys(input);
        for (var j = 0; j < keys.length; j++) {
          var k = keys[j];
          var lk = String(k).toLowerCase();
          if (ALLOWED[lk] && input[k]) out[lk] = String(input[k]);
        }
      }
    } catch (e) {}
    return out;
  }

  function reportIfComplete(hdrs) {
    if (!hdrs["authorization"] || !hdrs["x-client-id"]) return;
    try {
      var payload = JSON.stringify({
        headers: hdrs,
        pageURL: location.origin + location.pathname + (location.hash || "")
      });
      if (window.CdtHuaweiCapture && window.CdtHuaweiCapture.postMessage) {
        window.CdtHuaweiCapture.postMessage(payload);
      }
    } catch (e) {}
  }

  var origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function(resource, init) {
      var rawUrl = typeof resource === "string" ? resource : (resource && resource.url) || "";
      var captured = {};
      if (isTarget(rawUrl)) {
        if (resource && resource.headers) {
          Object.assign(captured, normalizeHeaders(resource.headers));
        }
        if (init && init.headers) {
          Object.assign(captured, normalizeHeaders(init.headers));
        }
      }
      var promise = origFetch.apply(this, arguments);
      if (promise && promise.then && isTarget(rawUrl)) {
        promise.then(function(resp) {
          if (resp && resp.status === 200 && isTarget(resp.url || rawUrl)) {
            reportIfComplete(captured);
          }
        }).catch(function() {});
      }
      return promise;
    };
  }

  var origOpen = XMLHttpRequest.prototype.open;
  var origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
  var origSend = XMLHttpRequest.prototype.send;

  XMLHttpRequest.prototype.open = function(method, url) {
    this.__cdtUrl = url;
    this.__cdtHeaders = {};
    return origOpen.apply(this, arguments);
  };

  XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
    if (this.__cdtHeaders && name) {
      var lk = String(name).toLowerCase();
      if (ALLOWED[lk] && value) this.__cdtHeaders[lk] = String(value);
    }
    return origSetHeader.apply(this, arguments);
  };

  XMLHttpRequest.prototype.send = function() {
    var xhr = this;
    if (isTarget(xhr.__cdtUrl || "")) {
      xhr.addEventListener("load", function() {
        if (xhr.status === 200) {
          reportIfComplete(xhr.__cdtHeaders || {});
        }
      });
    }
    return origSend.apply(this, arguments);
  };
})();
''';

/// 构建华为账号密码自动填充脚本（使用 `jsonEncode` 安全转义特殊字符）。
/// 仅在输入框为空（或 [overwrite] 为 true）时填充，并触发 `input` / `change` 事件
/// 以兼容 Vue/React 受控表单。当 [autoSubmit] 为 true 时，会在同一页面仅尝试一次
/// 点击「登录」按钮（绝不处理或绕过任何滑块/图形/短信验证码）。
String buildHtcAutofillScript({
  required String account,
  required String password,
  bool overwrite = false,
  bool autoSubmit = false,
}) {
  final accountJson = jsonEncode(account);
  final passwordJson = jsonEncode(password);
  final overwriteJson = overwrite ? 'true' : 'false';
  final autoSubmitBlock = autoSubmit
      ? r'''
  var readyToLogin = accInput && pwdInput && accInput.value && pwdInput.value;
  if (readyToLogin && !window.__cdtAutoLoginClicked) {
    window.__cdtAutoLoginClicked = true;
    setTimeout(function() {
      try {
        var btn = document.querySelector('[ht="click_login_btn"], button[type="submit"]');
        if (!btn) {
          var candidates = Array.prototype.slice.call(
            document.querySelectorAll('button, [role="button"], .hwid-login-btn, .button-base-box')
          );
          for (var k = 0; k < candidates.length; k++) {
            var c = candidates[k];
            if (!isVisible(c) || c.disabled || c.getAttribute('aria-disabled') === 'true') continue;
            var txt = (c.innerText || c.textContent || '').replace(/\s+/g, '').toLowerCase();
            if (txt === '登录' || txt === 'login' || txt === 'signin') {
              btn = c;
              break;
            }
          }
        }
        if (btn && isVisible(btn) && !btn.disabled && btn.getAttribute('aria-disabled') !== 'true') {
          btn.click();
        }
      } catch (e) {}
    }, 350);
  }'''
      : '';
  return '''
(function() {
  var ACC = $accountJson;
  var PWD = $passwordJson;
  var OVERWRITE = $overwriteJson;

  function setNativeValue(el, value) {
    try {
      var proto = window.HTMLInputElement && window.HTMLInputElement.prototype;
      var desc = proto && Object.getOwnPropertyDescriptor(proto, 'value');
      if (desc && desc.set) {
        desc.set.call(el, value);
      } else {
        el.value = value;
      }
      el.dispatchEvent(new Event('input', { bubbles: true }));
      el.dispatchEvent(new Event('change', { bubbles: true }));
      return true;
    } catch (e) {
      return false;
    }
  }

  function isVisible(el) {
    if (!el) return false;
    var style = window.getComputedStyle ? window.getComputedStyle(el) : null;
    if (style && (style.display === 'none' || style.visibility === 'hidden')) {
      return false;
    }
    return !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length);
  }

  var inputs = Array.prototype.slice.call(document.querySelectorAll('input'));
  var pwdInput = null;
  var accInput = null;

  for (var i = 0; i < inputs.length; i++) {
    var el = inputs[i];
    if (!isVisible(el) || el.disabled || el.readOnly) continue;
    var t = (el.getAttribute('type') || 'text').toLowerCase();
    if (!pwdInput && t === 'password') {
      pwdInput = el;
    } else if (!accInput && (t === 'text' || t === 'email' || t === 'tel')) {
      var hint = ((el.name || '') + ' ' + (el.id || '') + ' ' + (el.placeholder || '') + ' ' + (el.getAttribute('autocomplete') || '')).toLowerCase();
      if (hint.indexOf('account') >= 0 || hint.indexOf('user') >= 0 || hint.indexOf('email') >= 0 || hint.indexOf('phone') >= 0 || hint.indexOf('mail') >= 0 || hint.indexOf('mobile') >= 0 || hint.indexOf('账号') >= 0 || hint.indexOf('帐号') >= 0 || hint.indexOf('手机') >= 0 || hint.indexOf('邮箱') >= 0) {
        accInput = el;
      }
    }
  }

  if (!accInput && pwdInput) {
    for (var j = inputs.indexOf(pwdInput) - 1; j >= 0; j--) {
      var cand = inputs[j];
      if (!isVisible(cand) || cand.disabled || cand.readOnly) continue;
      var ct = (cand.getAttribute('type') || 'text').toLowerCase();
      if (ct === 'text' || ct === 'email' || ct === 'tel') {
        accInput = cand;
        break;
      }
    }
  }

  var filled = 0;
  if (accInput && ACC && (OVERWRITE || !accInput.value)) {
    if (setNativeValue(accInput, ACC)) filled++;
  }
  if (pwdInput && PWD && (OVERWRITE || !pwdInput.value)) {
    if (setNativeValue(pwdInput, PWD)) filled++;
  }
$autoSubmitBlock
  return filled;
})();
''';
}
