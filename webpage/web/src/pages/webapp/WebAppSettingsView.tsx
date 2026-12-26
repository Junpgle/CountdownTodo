import { RefreshCw, LogOut, Info } from 'lucide-react';
import { ApiService } from '../../services/api';
import type { User } from '../../types';

interface WebAppSettingsViewProps {
  user: User;
  effectiveTier: string;
  syncCountToday: number;
  syncLimit: number;
  isSyncing: boolean;
  onForceSync: () => void;
  onBack: () => void;
  onLogout: () => void;
}

export const WebAppSettingsView = ({
  user,
  effectiveTier,
  syncCountToday,
  syncLimit,
  isSyncing,
  onForceSync,
  onBack,
  onLogout,
}: WebAppSettingsViewProps) => {
  const syncProgress = Math.min(100, (syncCountToday / syncLimit) * 100);

  return (
    <div className="max-w-2xl mx-auto space-y-6 animate-in fade-in duration-300 pt-8 px-4 w-full">
      <h2 className="text-3xl font-black text-slate-800 mb-8">账号与设置</h2>

      <div className="bg-white p-8 rounded-3xl shadow-sm border border-slate-100 mb-6">
        <div className="flex justify-between items-start mb-6">
          <div>
            <p className="text-sm font-bold text-slate-400 mb-1 tracking-widest uppercase">
              当前账号
            </p>
            <p className="font-black text-3xl text-slate-800">{user.username}</p>
            <p className="text-slate-500 mt-1">{user.email}</p>
          </div>
          <div
            className={`px-4 py-1.5 rounded-xl text-sm font-bold border ${
              effectiveTier === 'Pro' || effectiveTier === 'ProMax'
                ? 'bg-indigo-50 text-indigo-600 border-indigo-100'
                : effectiveTier === 'admin'
                  ? 'bg-purple-50 text-purple-600 border-purple-100'
                  : 'bg-slate-50 text-slate-600 border-slate-200'
            }`}
          >
            {effectiveTier === 'Pro'
              ? 'Pro 专业版'
              : effectiveTier === 'admin'
                ? 'Admin 管理员'
                : effectiveTier === 'ProMax'
                  ? 'ProMax 旗舰版'
                  : 'Free 免费版'}
          </div>
        </div>

        <div className="mt-2 flex items-center gap-2">
          <div
            className={`px-2 py-1 rounded-lg text-[10px] font-black uppercase tracking-wider ${
              ApiService.getBackendKey() === 'aliyun'
                ? 'bg-orange-50 text-orange-600 border border-orange-100'
                : 'bg-blue-50 text-blue-600 border border-blue-100'
            }`}
          >
            {ApiService.getBackendKey() === 'aliyun'
              ? 'Aliyun ECS Node'
              : 'Cloudflare Worker'}
          </div>
          <p className="text-[10px] text-slate-400 font-bold uppercase tracking-widest">
            {ApiService.getBackendUrl()}
          </p>
        </div>

        <div className="pt-6 border-t border-slate-100">
          <div className="flex justify-between items-end mb-3">
            <div>
              <p className="text-sm font-bold text-slate-500 mb-1">今日同步次数进度</p>
              <p className="text-xs text-slate-400">已自动向云端拉取最新统计</p>
            </div>
            <div className="text-right">
              <span className="text-2xl font-black text-indigo-600">{syncCountToday}</span>
              <span className="text-sm font-bold text-slate-400 ml-1">/ {syncLimit} 次</span>
            </div>
          </div>
          <div className="w-full h-3 bg-slate-100 rounded-full overflow-hidden">
            <div
              className={`h-full rounded-full transition-all duration-500 ${
                syncProgress > 90 ? 'bg-red-500' : 'bg-indigo-500'
              }`}
              style={{ width: `${syncProgress}%` }}
            />
          </div>
        </div>
      </div>

      <button
        onClick={onForceSync}
        disabled={isSyncing}
        className="w-full flex justify-center items-center gap-2 bg-amber-50 text-amber-600 hover:bg-amber-100 font-bold py-5 rounded-2xl transition disabled:opacity-50 active:scale-[0.98]"
      >
        <RefreshCw className={`w-5 h-5 ${isSyncing ? 'animate-spin' : ''}`} />
        {isSyncing ? '正在拉取云端全量数据...' : '强制拉取全量数据 (修复不一致)'}
      </button>

      <button
        onClick={onBack}
        className="w-full flex justify-center items-center gap-2 bg-indigo-50 text-indigo-600 hover:bg-indigo-100 font-bold py-5 rounded-2xl transition active:scale-[0.98]"
      >
        <Info className="w-5 h-5" /> 查看产品详细介绍
      </button>

      <button
        onClick={onLogout}
        className="w-full flex justify-center items-center gap-2 bg-red-50 text-red-600 hover:bg-red-100 font-bold py-5 rounded-2xl transition active:scale-[0.98]"
      >
        <LogOut className="w-5 h-5" /> 退出当前账号
      </button>
    </div>
  );
};
