import {
  X,
  RefreshCw,
  ChevronRight,
  History as HistoryIcon,
  ExternalLink,
} from 'lucide-react';
import { CURRENT_WEB_VERSION } from '../webapp-utils';

export interface RemotePomData {
  active: boolean;
  timestamp: number;
  targetEnd: number;
  mode: number;
  todoTitle: string;
  todoUuid: string | null;
  sessionUuid: string | null;
  tags: string[];
  note: string;
  duration: number;
  isPaused?: boolean;
  pausedAtMs?: number;
  accumulatedMs?: number;
  pauseStartMs?: number;
}

type NativeAppManifest = {
  update_info?: {
    full_package_url?: string;
    PC_package_url?: string;
    android_arch_packages?: Record<string, string>;
  };
};

const NATIVE_APP_MANIFEST_URL =
  'https://raw.githubusercontent.com/Junpgle/CountdownTodo/refs/heads/master/update_manifest.json';
const NATIVE_APP_RELEASE_URL = 'https://github.com/Junpgle/CountdownTodo/releases';

const formatDeepLinkDate = (date: Date) => {
  const yyyy = date.getFullYear();
  const mm = String(date.getMonth() + 1).padStart(2, '0');
  const dd = String(date.getDate()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd}`;
};

const getVisitorPlatform = () => {
  const ua = navigator.userAgent.toLowerCase();
  const platform = navigator.platform.toLowerCase();
  if (ua.includes('android')) return 'android';
  if (ua.includes('windows') || platform.includes('win')) return 'windows';
  return 'unknown';
};

const resolveNativeDownloadUrl = async () => {
  try {
    const response = await fetch(NATIVE_APP_MANIFEST_URL, { cache: 'no-store' });
    if (!response.ok) throw new Error(`Manifest ${response.status}`);
    const manifest = (await response.json()) as NativeAppManifest;
    const info = manifest.update_info ?? {};
    const platform = getVisitorPlatform();

    if (platform === 'windows' && info.PC_package_url) {
      return info.PC_package_url;
    }

    if (platform === 'android') {
      const archUrl = Object.values(info.android_arch_packages ?? {}).find(Boolean);
      return archUrl || info.full_package_url || NATIVE_APP_RELEASE_URL;
    }

    return info.PC_package_url || info.full_package_url || NATIVE_APP_RELEASE_URL;
  } catch {
    return NATIVE_APP_RELEASE_URL;
  }
};

const openTimelineReportInApp = () => {
  const deepLink = `countdowntodo://timeline/report?dimension=daily&date=${formatDeepLinkDate(new Date())}`;
  window.location.href = deepLink;
};

const downloadNativeApp = async () => {
  window.location.href = await resolveNativeDownloadUrl();
};

const formatHistoryTime = (timestamp: unknown) => {
  const ms = typeof timestamp === 'number' ? timestamp : Number(timestamp || 0);
  if (!ms) return '未知时间';
  return new Date(ms).toLocaleString('zh-CN', { hour12: false });
};

const getFieldValue = (obj: Record<string, unknown>, keys: string[]) => {
  for (const key of keys) {
    if (Object.prototype.hasOwnProperty.call(obj, key)) {
      return obj[key];
    }
  }
  return undefined;
};

const formatDiffValue = (field: string, val: unknown) => {
  const toMs = (v: unknown) => {
    if (v === null || v === undefined || v === '') return 0;
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  };

  if (field === 'recurrence') {
    const names = ['不重复', '每天', '自定义天数', '每周', '每月', '每年', '工作日'];
    const idx = Number(val ?? 0);
    return names[idx] ?? String(val ?? '无');
  }
  if (field === 'is_all_day') {
    return val === 1 || val === true ? '是' : '否';
  }
  if (field === 'collab_type') {
    return Number(val ?? 0) === 1 ? '每个人独立完成' : '全员共同协作';
  }
  if (field === 'is_completed') {
    return val === 1 || val === true ? '已完成' : '待办';
  }
  if (field === 'is_deleted') {
    return val === 1 || val === true ? '已删除' : '正常';
  }
  if (field === 'reminder_minutes') {
    const m = Number(val ?? -1);
    return m < 0 ? '无' : `提前${m}分钟`;
  }
  if (
    field === 'due_date' ||
    field === 'created_date' ||
    field === 'target_time' ||
    field === 'recurrence_end_date'
  ) {
    const ms = toMs(val);
    return ms > 0 ? formatHistoryTime(ms) : '无';
  }
  if (field === 'custom_interval_days') {
    const n = Number(val ?? 0);
    return n > 0 ? `每${n}天` : '无';
  }
  if (val === null || val === undefined || val === '') return '无';
  return String(val);
};

const TODO_HISTORY_FIELDS = [
  { key: 'content', aliases: ['content', 'title'], label: '内容' },
  { key: 'remark', aliases: ['remark'], label: '备注' },
  { key: 'due_date', aliases: ['due_date', 'dueDate'], label: '截止时间' },
  { key: 'created_date', aliases: ['created_date', 'createdDate'], label: '开始时间' },
  { key: 'recurrence', aliases: ['recurrence'], label: '重复规则' },
  { key: 'recurrence_end_date', aliases: ['recurrence_end_date', 'recurrenceEndDate'], label: '循环截止时间' },
  { key: 'custom_interval_days', aliases: ['custom_interval_days', 'customIntervalDays'], label: '循环间隔' },
  { key: 'reminder_minutes', aliases: ['reminder_minutes', 'reminderMinutes'], label: '提醒时间' },
  { key: 'is_all_day', aliases: ['is_all_day', 'isAllDay'], label: '全天事件' },
  { key: 'group_id', aliases: ['group_id', 'groupId'], label: '文件夹' },
  { key: 'team_uuid', aliases: ['team_uuid', 'teamUuid'], label: '团队归属' },
  { key: 'collab_type', aliases: ['collab_type', 'collabType'], label: '协作方式' },
  { key: 'is_completed', aliases: ['is_completed', 'isDone'], label: '状态' },
  { key: 'is_deleted', aliases: ['is_deleted'], label: '删除状态' },
];

const COUNTDOWN_HISTORY_FIELDS = [
  { key: 'title', aliases: ['title', 'content'], label: '标题' },
  { key: 'target_time', aliases: ['target_time', 'targetDate'], label: '目标时间' },
  { key: 'is_deleted', aliases: ['is_deleted'], label: '删除状态' },
];

const buildDiffRows = (
  item: Record<string, unknown>,
  historyTarget: { uuid: string; table: string; title: string } | null,
) => {
  const before =
    item.before_data && typeof item.before_data === 'object'
      ? (item.before_data as Record<string, unknown>)
      : null;
  const after =
    item.after_data && typeof item.after_data === 'object'
      ? (item.after_data as Record<string, unknown>)
      : null;

  if (!before || !after || !historyTarget) {
    return [] as Array<{ label: string; from: string; to: string }>;
  }

  const fields =
    historyTarget.table === 'countdowns' ? COUNTDOWN_HISTORY_FIELDS : TODO_HISTORY_FIELDS;

  return fields
    .map((f) => {
      const bVal = getFieldValue(before, f.aliases);
      const aVal = getFieldValue(after, f.aliases);
      const from = formatDiffValue(f.key, bVal);
      const to = formatDiffValue(f.key, aVal);
      return { label: f.label, from, to };
    })
    .filter((r) => r.from !== r.to);
};

export const ReportLauncherModal = ({ onClose }: { onClose: () => void }) => (
  <div className="fixed inset-0 z-[70] bg-slate-950/50 backdrop-blur-sm flex items-center justify-center p-4 animate-in fade-in duration-200">
    <div className="w-full max-w-md bg-white rounded-[2rem] shadow-2xl border border-slate-100 p-6 sm:p-8 animate-in zoom-in-95 duration-200">
      <div className="flex items-start justify-between gap-4 mb-6">
        <div className="flex items-start gap-3">
          <div className="w-11 h-11 rounded-2xl bg-indigo-50 text-indigo-600 flex items-center justify-center shrink-0">
            <HistoryIcon className="w-5 h-5" />
          </div>
          <div>
            <h3 className="text-xl font-black text-slate-900">个人时间轴报告</h3>
            <p className="text-sm text-slate-500 mt-1 leading-relaxed">
              选择打开已安装的客户端，或手动下载适合当前设备的安装包。
            </p>
          </div>
        </div>
        <button
          onClick={onClose}
          className="p-2 rounded-full bg-slate-100 text-slate-500 hover:bg-slate-200 transition"
        >
          <X className="w-5 h-5" />
        </button>
      </div>

      <div className="space-y-3">
        <button
          onClick={openTimelineReportInApp}
          className="w-full flex items-center justify-center gap-2 bg-indigo-600 hover:bg-indigo-700 text-white py-4 rounded-2xl font-black transition shadow-lg shadow-indigo-500/25 active:scale-[0.98]"
        >
          打开App查看报告
          <ExternalLink className="w-5 h-5" />
        </button>
        <button
          onClick={downloadNativeApp}
          className="w-full flex items-center justify-center gap-2 bg-slate-100 hover:bg-slate-200 text-slate-800 py-4 rounded-2xl font-black transition active:scale-[0.98]"
        >
          下载App
          <ChevronRight className="w-5 h-5" />
        </button>
      </div>
    </div>
  </div>
);

interface HistoryModalProps {
  historyTarget: { uuid: string; table: string; title: string } | null;
  historyTab: 'local' | 'cloud';
  onSelectTab: (tab: 'local' | 'cloud') => void;
  historyLoading: boolean;
  historyError: string;
  historyItems: Array<Record<string, unknown>>;
  localHistoryItems: Array<Record<string, unknown>>;
  historyRollbackLoadingId: number | string | null;
  onRollback: (id: number | string) => void;
  onClose: () => void;
}

export const HistoryModal = ({
  historyTarget,
  historyTab,
  onSelectTab,
  historyLoading,
  historyError,
  historyItems,
  localHistoryItems,
  historyRollbackLoadingId,
  onRollback,
  onClose,
}: HistoryModalProps) => (
  <div className="fixed inset-0 z-[65] bg-slate-900/45 backdrop-blur-sm flex items-center justify-center p-4 animate-in fade-in duration-200">
    <div className="bg-white w-full max-w-2xl max-h-[85vh] overflow-y-auto rounded-[2rem] p-6 sm:p-8 shadow-2xl animate-in zoom-in-95 duration-200 custom-scrollbar">
      <div className="flex justify-between items-center mb-5 sticky top-0 bg-white z-10 py-2">
        <div className="min-w-0">
          <h4 className="font-black text-xl text-slate-800 truncate">版本历史</h4>
          <p className="text-xs text-slate-400 font-bold truncate">
            {historyTarget?.title || '未命名记录'}
          </p>
        </div>
        <button
          onClick={onClose}
          className="p-2 bg-slate-100 rounded-full text-slate-500 hover:bg-slate-200 transition"
        >
          <X className="w-5 h-5" />
        </button>
      </div>

      <div className="mb-4 flex items-center gap-2">
        <button
          onClick={() => onSelectTab('local')}
          className={`px-3 py-1.5 rounded-lg text-xs font-black transition ${
            historyTab === 'local'
              ? 'bg-slate-900 text-white'
              : 'bg-slate-100 text-slate-500 hover:bg-slate-200'
          }`}
        >
          本地 ({localHistoryItems.length})
        </button>
        <button
          onClick={() => onSelectTab('cloud')}
          className={`px-3 py-1.5 rounded-lg text-xs font-black transition ${
            historyTab === 'cloud'
              ? 'bg-indigo-600 text-white'
              : 'bg-slate-100 text-slate-500 hover:bg-slate-200'
          }`}
        >
          云端 ({historyItems.length})
        </button>
      </div>

      {historyTab === 'cloud' && historyLoading ? (
        <div className="py-12 flex items-center justify-center text-slate-400 gap-2">
          <RefreshCw className="w-4 h-4 animate-spin" />
          <span className="text-sm font-bold">正在加载历史...</span>
        </div>
      ) : historyTab === 'cloud' && historyError ? (
        <div className="rounded-2xl border border-amber-200 bg-amber-50 p-4 text-amber-700 text-sm font-medium">
          {historyError}
        </div>
      ) : (historyTab === 'local' ? localHistoryItems : historyItems).length === 0 ? (
        <div className="rounded-2xl border border-slate-200 bg-slate-50 p-6 text-slate-500 text-sm font-medium text-center">
          {historyTab === 'local' ? '暂无本地记录' : '暂无云端历史记录'}
        </div>
      ) : (
        <div className="space-y-3">
          {(historyTab === 'local' ? localHistoryItems : historyItems).map((item, idx) => {
            const id = item.id as number | string;
            const isFirst = idx === 0;
            const diffRows = buildDiffRows(item, historyTarget);
            return (
              <div
                key={`${id}_${idx}`}
                className="border border-slate-200 rounded-2xl p-4 bg-white"
              >
                <div className="flex flex-wrap items-center gap-2 justify-between">
                  <div className="flex items-center gap-2 min-w-0">
                    <span className="px-2 py-0.5 rounded-md bg-indigo-50 text-indigo-600 text-[10px] font-black uppercase tracking-wider">
                      {String(item.op_type || 'UPDATE')}
                    </span>
                    {item.is_pending_sync === true && (
                      <span className="px-2 py-0.5 rounded-md bg-amber-50 text-amber-600 text-[10px] font-black uppercase tracking-wider">
                        待同步
                      </span>
                    )}
                    <span className="text-xs text-slate-400 font-bold truncate">
                      {String(item.operator_name || '系统')}
                    </span>
                  </div>
                  <span className="text-[11px] text-slate-400 font-medium">
                    {formatHistoryTime(item.timestamp)}
                  </span>
                </div>

                {diffRows.length > 0 ? (
                  <div className="mt-3 rounded-xl bg-slate-50 border border-slate-200 p-3 space-y-2">
                    {diffRows.map((row, i) => (
                      <div key={`${id}_diff_${i}`} className="text-xs">
                        <div className="font-bold text-indigo-600 mb-0.5">{row.label}</div>
                        <div className="flex items-center gap-2 text-slate-500">
                          <span className="line-through text-slate-400">{row.from}</span>
                          <span>→</span>
                          <span className="text-slate-700 font-bold">{row.to}</span>
                        </div>
                      </div>
                    ))}
                  </div>
                ) : (
                  <div className="mt-3 text-xs text-slate-400 italic">无可展示的字段差异</div>
                )}

                <div className="mt-3 flex justify-end">
                  {historyTab === 'cloud' && !isFirst && (
                    <button
                      onClick={() => onRollback(id)}
                      disabled={historyRollbackLoadingId === id}
                      className="px-3 py-1.5 text-xs font-black rounded-lg bg-indigo-600 text-white hover:bg-indigo-700 disabled:opacity-50 transition"
                    >
                      {historyRollbackLoadingId === id ? '回滚中...' : '回滚到此版本'}
                    </button>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  </div>
);

export const UpdateInfoModal = ({
  updateInfo,
  onClose,
}: {
  updateInfo: { version: string; title: string; desc: string };
  onClose: () => void;
}) => (
  <div className="fixed inset-0 z-[70] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-4 animate-in fade-in duration-300">
    <div className="bg-white w-full max-sm rounded-[2.5rem] p-8 shadow-2xl flex flex-col items-center text-center animate-in zoom-in-95 duration-300">
      <div className="w-16 h-16 bg-blue-50 text-blue-600 rounded-full flex items-center justify-center mb-6">
        <RefreshCw className="w-8 h-8" />
      </div>
      <h3 className="text-2xl font-black text-slate-800 mb-2">{updateInfo.title}</h3>
      <p className="text-sm font-bold text-slate-400 mb-6 bg-slate-50 px-4 py-1 rounded-full border border-slate-100">
        v{CURRENT_WEB_VERSION} ➔ v{updateInfo.version}
      </p>
      <p className="text-slate-600 leading-relaxed mb-8 whitespace-pre-line font-medium">
        {updateInfo.desc}
      </p>
      <button
        onClick={() => window.location.reload()}
        className="w-full bg-blue-600 text-white font-black text-lg py-4 rounded-2xl hover:bg-blue-700 transition shadow-xl shadow-blue-600/30 active:scale-[0.98] flex items-center justify-center gap-2"
      >
        <RefreshCw className="w-5 h-5" /> 立即刷新更新
      </button>
      <button
        onClick={onClose}
        className="mt-4 text-sm font-bold text-slate-400 hover:text-slate-600 transition"
      >
        稍后提醒我
      </button>
    </div>
  </div>
);
