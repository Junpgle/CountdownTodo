class DatabaseSchemaChange {
  final int version;
  final String title;
  final List<String> changes;

  const DatabaseSchemaChange({
    required this.version,
    required this.title,
    required this.changes,
  });
}

abstract final class DatabaseSchemaHistory {
  static const int currentVersion = 64;

  /// SQLite 架构版本记录，按新到旧排列。
  static const List<DatabaseSchemaChange> changes = [
    DatabaseSchemaChange(
      version: 64,
      title: '待办完成时间索引优化',
      changes: [
        '新增 todos(is_deleted, is_completed, completed_at) 复合索引，加速时间轴与历史完成查询。',
      ],
    ),
    DatabaseSchemaChange(
      version: 63,
      title: '本地大对象迁移与同步日志索引优化',
      changes: [
        '新增 ai_chat_sessions、ai_chat_messages 与 thirty_day_challenges 本地数据表，减少 SharedPreferences 内存驻留。',
        '补充已同步 op_logs 清理索引，支持定期回收历史同步日志。',
      ],
    ),
    DatabaseSchemaChange(
      version: 62,
      title: '习惯常用饮品图标自定义与云同步',
      changes: [
        '新增 habit_drink_options 表保存戒饮/控糖习惯的自定义常用饮品图标与名称。',
        '支持多端增量云同步，旧服务端未声明能力时保留本地待同步记录。',
      ],
    ),
    DatabaseSchemaChange(
      version: 61,
      title: '待办完成时间戳',
      changes: [
        '为待办增加独立的 completed_at 字段，区分完成时间与最后修改时间。',
        '时间轴基于完成时间而非同步修改时间展示，防止旧打卡穿越到今天。',
      ],
    ),
    DatabaseSchemaChange(
      version: 60,
      title: '未安排时间的待办',
      changes: ['待办安排开始时间允许为空，保留未安排时间的语义。'],
    ),
    DatabaseSchemaChange(
      version: 59,
      title: '重复待办跳过本期',
      changes: ['为待办期次及协作成员状态增加独立的跳过标记。', '保留本机待同步标记，旧服务端不支持时不覆盖本地跳过状态。'],
    ),
    DatabaseSchemaChange(
      version: 58,
      title: '本机规划草稿',
      changes: ['增加按账号及成员隔离的本机规划草稿，不参与同步或时间占用。', '草稿修订号保护并发暂存，固定目标标识避免重复新建规划。'],
    ),
    DatabaseSchemaChange(
      version: 57,
      title: '还款账户与余额同步',
      changes: ['贷款还款保存付款账户，账户余额扣减本金及利息。', '已有付款方式余额记录加入待同步队列。'],
    ),
    DatabaseSchemaChange(
      version: 56,
      title: '付款余额快照时间',
      changes: ['将付款方式余额的录入时间与记录修改时间分开保存。', '编辑备注或恢复余额记录时，保留原有余额快照时间。'],
    ),
    DatabaseSchemaChange(
      version: 55,
      title: '记账分类名称自定义',
      changes: [
        '系统预设的大类和小类均可自定义名称，并保留原有自定义图标。',
        '云同步服务支持名称覆盖标记，旧服务端不会误确认名称变更。',
      ],
    ),
    DatabaseSchemaChange(
      version: 54,
      title: '付款方式月度额度',
      changes: ['支持按月份和付款方式分别设置可用额度。', '为每种付款方式显示本月已用金额和剩余金额。'],
    ),
    DatabaseSchemaChange(
      version: 53,
      title: '记账分类自定义图标同步',
      changes: ['系统预设分类允许自定义图标，并在个人设备间云同步。', '区分系统默认图标与用户修改，避免新设备初始化覆盖云端图标。'],
    ),
    DatabaseSchemaChange(
      version: 52,
      title: 'MiMo 精确计费',
      changes: [
        '保存缓存输入、图像/音频/视频和推理 Token 等 MiMo usage 明细。',
        '按缓存输入、未缓存输入和输出价格计算 MiMo 按量费用，ASR 按音频时长计费。',
      ],
    ),
    DatabaseSchemaChange(
      version: 51,
      title: '贷款管理',
      changes: ['新增贷款本金、年利率、期限和还款方式记录。', '自动生成等额本息或等额本金还款计划，支持标记还款并记录利息支出。'],
    ),
    DatabaseSchemaChange(
      version: 50,
      title: '账单分期',
      changes: ['支持将一笔账单按月拆分到指定期数，金额按分精确分摊。', '分期账单共享分期组标识，可在列表中查看期数并整组删除。'],
    ),
    DatabaseSchemaChange(
      version: 49,
      title: 'AI 调用用量与费用',
      changes: [
        '本地记录 AI 对话、标题与识图调用的用量、模型和计算费用。',
        '按日聚合已定价调用并自动写入个人记账，保留价格未配置的调用明细。',
      ],
    ),
    DatabaseSchemaChange(
      version: 48,
      title: '记账待同步标记',
      changes: [
        '为六张个人记账表增加 pending_sync，避免因设备时间偏差漏传本地修改。',
        '同步成功后按请求快照安全确认，失败、冲突或并发修改时保留待同步状态。',
      ],
    ),
    DatabaseSchemaChange(
      version: 47,
      title: '记账自动化',
      changes: ['新增周期账单规则，支持每月/每年提醒和到期自动记账。', '新增快捷记账模板，支持桌面端快捷录入。'],
    ),
    DatabaseSchemaChange(
      version: 46,
      title: '个人记账预算',
      changes: ['新增按月份和分类设置的个人预算表。', '支持总预算、分类预算和本地预算进度统计。'],
    ),
    DatabaseSchemaChange(
      version: 45,
      title: '个人记账',
      changes: ['新增个人记账交易、分类和付款方式表。', '金额以最小货币单位整数保存，支持离线账单和月度统计。'],
    ),
    DatabaseSchemaChange(
      version: 44,
      title: '本地私密日记',
      changes: ['新增日记和日记图片表，支持文字与图片的本地记录。', '日记不进入云端同步，也不提供公开分享。'],
    ),
    DatabaseSchemaChange(
      version: 43,
      title: '睡眠训练暂停检查点',
      changes: ['保存暂停时的阶段、稳定天数和逻辑日期，确保恢复训练时多端继续同一进度。'],
    ),
    DatabaseSchemaChange(
      version: 42,
      title: '习惯打卡去重索引安全迁移',
      changes: ['升级前清理历史重复 dedupe_key，避免唯一索引创建失败。'],
    ),
    DatabaseSchemaChange(
      version: 41,
      title: '睡眠训练逻辑时区',
      changes: ['为睡眠训练计划保存训练起始时区，确保不同设备使用同一逻辑日期推进阶段。'],
    ),
    DatabaseSchemaChange(
      version: 40,
      title: '待办专注记录定向查询索引',
      changes: ['为待办关联的专注记录增加联合索引，避免编辑待办时读取全部历史记录。'],
    ),
    DatabaseSchemaChange(
      version: 39,
      title: '规划块关联查询索引',
      changes: ['为待办关联规划块增加联合索引，提升编辑待办时的规划记录加载速度。'],
    ),
    DatabaseSchemaChange(
      version: 38,
      title: '待办全文索引维护',
      changes: ['重建待办 FTS 触发器：软删除时移除索引条目，并仅在可搜索字段变化时更新索引。'],
    ),
    DatabaseSchemaChange(
      version: 37,
      title: '习惯默认专注时长',
      changes: ['为习惯目标表新增 default_focus_minutes，记录时长型习惯点击开始专注时的默认时长。'],
    ),
    DatabaseSchemaChange(
      version: 36,
      title: '习惯追踪',
      changes: [
        '新增习惯目标表，保存习惯身份、来源与展示设置。',
        '新增习惯规则版本表，按生效时间段保存目标规则。',
        '新增数量型和时间点型打卡记录表，支持事件级合并与同步。',
        '增加习惯日期与同步索引，提升日历与增量查询效率。',
      ],
    ),
    DatabaseSchemaChange(
      version: 35,
      title: '固定日程同步安全',
      changes: ['为 fixed_schedules 保存所有者标识，避免团队成员误操作团队归属。'],
    ),
    DatabaseSchemaChange(
      version: 34,
      title: '固定日程自定义重复间隔',
      changes: ['为 fixed_schedules 新增 custom_interval_days，确保自定义重复规则可跨端编辑。'],
    ),
    DatabaseSchemaChange(
      version: 33,
      title: '独立固定日程',
      changes: [
        '新增 fixed_schedules 表，独立保存固定日程、重复规则、提醒和关联待办。',
        '新增日期与外部来源索引，提升日程查询和外部日历匹配效率。',
      ],
    ),
    DatabaseSchemaChange(
      version: 32,
      title: '专注暂停详情',
      changes: ['为专注记录新增暂停总时长和暂停区间字段，保留完整暂停明细。'],
    ),
    DatabaseSchemaChange(
      version: 31,
      title: '专注标签归档',
      changes: ['为专注标签新增归档状态，支持隐藏停用标签而不删除历史数据。'],
    ),
    DatabaseSchemaChange(
      version: 30,
      title: '屏幕时间元数据',
      changes: ['为屏幕时间记录补充设备名称和应用分类字段。', '修复旧数据库的屏幕时间表结构并补齐日期索引。'],
    ),
    DatabaseSchemaChange(
      version: 29,
      title: '专注记录备注',
      changes: ['为专注记录新增备注字段。'],
    ),
    DatabaseSchemaChange(
      version: 28,
      title: '分类建议反馈',
      changes: ['新增建议反馈表和查询索引，用于学习关键词分类建议的采纳结果。'],
    ),
    DatabaseSchemaChange(
      version: 27,
      title: '勋章智能推荐',
      changes: ['新增勋章推荐跟踪表，保存推荐次数、成功次数和模型参数。'],
    ),
    DatabaseSchemaChange(
      version: 26,
      title: '专注冲突处理',
      changes: ['为专注标签和专注记录补充冲突标记与冲突快照字段。'],
    ),
    DatabaseSchemaChange(
      version: 25,
      title: '待办规划块',
      changes: ['新增待办规划块表，保存计划时段、番茄钟配置、提醒和日历关联。', '为专注记录新增规划块关联字段。'],
    ),
    DatabaseSchemaChange(
      version: 24,
      title: '课程结构自愈',
      changes: ['再次触发旧课程表字段检查，修复个别设备升级后仍缺少同步字段的问题。'],
    ),
    DatabaseSchemaChange(
      version: 23,
      title: '旧课表兼容修复',
      changes: ['为旧课程表补齐删除状态、数据版本和创建/更新时间等同步字段。'],
    ),
    DatabaseSchemaChange(
      version: 22,
      title: '远端条目忽略记录',
      changes: ['新增远端条目忽略表，记录无需再次拉取或恢复的云端数据。'],
    ),
    DatabaseSchemaChange(
      version: 21,
      title: '屏幕时间记录',
      changes: ['新增屏幕时间表和日期索引，按日期、应用与设备保存使用时长。'],
    ),
    DatabaseSchemaChange(
      version: 20,
      title: '同步错误字段修复',
      changes: ['再次检查并补齐操作日志的同步错误字段，避免旧库同步中断。'],
    ),
    DatabaseSchemaChange(
      version: 19,
      title: '倒数日完成状态',
      changes: ['为倒数日新增完成状态，支持时间轴统计与历史状态展示。'],
    ),
    DatabaseSchemaChange(
      version: 18,
      title: '搜索时段权重',
      changes: ['为搜索历史新增早晨、下午、晚间和深夜的分时计数字段。'],
    ),
    DatabaseSchemaChange(
      version: 17,
      title: '搜索历史',
      changes: ['新增搜索历史表，记录关键词、最近搜索时间和使用频次。'],
    ),
    DatabaseSchemaChange(
      version: 16,
      title: '课程同步元数据',
      changes: ['为课程补齐删除状态、数据版本和创建/更新时间字段。'],
    ),
    DatabaseSchemaChange(
      version: 15,
      title: '同步失败原因',
      changes: ['为操作日志新增同步错误字段，保留失败原因以便重试和诊断。'],
    ),
    DatabaseSchemaChange(
      version: 14,
      title: '时间日志协议对齐',
      changes: ['重建时间日志表，使标题、标签、备注、设备和团队字段与同步协议一致。'],
    ),
    DatabaseSchemaChange(
      version: 13,
      title: '专注标签',
      changes: ['新增专注标签表，保存标签名称、颜色和同步状态。'],
    ),
    DatabaseSchemaChange(
      version: 12,
      title: '时间日志',
      changes: ['新增时间日志表，开始持久化任务时段、分类和备注。'],
    ),
    DatabaseSchemaChange(
      version: 11,
      title: '专注记录与课程',
      changes: ['新增专注记录表和课程表。'],
    ),
    DatabaseSchemaChange(
      version: 10,
      title: '离线审计日志',
      changes: ['新增本地审计日志表，支持离线查看数据变更历史。'],
    ),
    DatabaseSchemaChange(
      version: 9,
      title: '版本冲突元数据',
      changes: ['为待办、倒数日和待办组新增冲突标记与冲突快照。', '为待办新增全天状态。'],
    ),
    DatabaseSchemaChange(
      version: 8,
      title: '循环任务与提醒',
      changes: ['为待办新增循环规则、自定义间隔、结束日期和提前提醒字段。'],
    ),
    DatabaseSchemaChange(
      version: 7,
      title: '独立完成进度',
      changes: ['新增团队待办成员完成情况表，支持成员独立完成。'],
    ),
    DatabaseSchemaChange(version: 6, title: '协作模式', changes: ['为待办新增协作类型字段。']),
    DatabaseSchemaChange(
      version: 5,
      title: '核心字段与全文检索修复',
      changes: ['补齐待办和待办组的基础协作字段。', '重新检测并建立 FTS 全文检索结构。'],
    ),
    DatabaseSchemaChange(
      version: 4,
      title: '预留版本',
      changes: ['该版本号未单独发布，没有独立的数据库结构迁移。'],
    ),
    DatabaseSchemaChange(
      version: 3,
      title: '协作元数据',
      changes: ['为待办、倒数日和待办组补充创建者与团队名称字段。'],
    ),
    DatabaseSchemaChange(
      version: 2,
      title: '团队字段与搜索索引',
      changes: ['为待办补充团队标识和团队名称。', '重建待办全文检索虚表与触发器。'],
    ),
    DatabaseSchemaChange(
      version: 1,
      title: 'SQLite 基础架构',
      changes: ['引入待办、离线操作日志和 FTS 全文检索等本地 SQLite 基础结构。'],
    ),
  ];
}
