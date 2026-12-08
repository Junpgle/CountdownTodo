part of '../finance_bill_import_parser.dart';

({FinanceTransactionType type, bool isNeutral, String? neutralReason})
_resolveType({
  required String direction,
  required String amountHintDirection,
  required String status,
  required String rawCategory,
  required String? merchant,
  required String? itemDescription,
  required String? note,
}) {
  final isRefundSignal =
      status.contains('退款') ||
      rawCategory.contains('退款') ||
      (itemDescription?.contains('退款') == true);
  final isCampusTransfer = _isCampusCardTransfer(
    rawCategory: rawCategory,
    merchant: merchant,
    itemDescription: itemDescription,
    note: note,
  );

  final dirLower = direction.trim().toLowerCase();
  final isTransferDir =
      dirLower == '转账' ||
      dirLower == '转出' ||
      dirLower == '转入' ||
      dirLower == '账户互转' ||
      dirLower == 'transfer' ||
      dirLower == 'xfer';
  final isExpenseDir =
      dirLower == '支出' ||
      dirLower == '支' ||
      dirLower == '借' ||
      dirLower == '借方' ||
      dirLower == '借记' ||
      dirLower == '付款' ||
      dirLower == '消费' ||
      dirLower == 'expense' ||
      dirLower == 'debit' ||
      dirLower == 'out' ||
      dirLower == 'outflow' ||
      dirLower == 'dr' ||
      dirLower == 'payment';
  final isIncomeDir =
      dirLower == '收入' ||
      dirLower == '收' ||
      dirLower == '贷' ||
      dirLower == '贷方' ||
      dirLower == '贷记' ||
      dirLower == '收款' ||
      dirLower == '入账' ||
      dirLower == 'income' ||
      dirLower == 'credit' ||
      dirLower == 'in' ||
      dirLower == 'inflow' ||
      dirLower == 'cr' ||
      dirLower == 'deposit';
  final isRefundDir = dirLower == '退款' || dirLower == 'refund';
  final isNeutralDir =
      dirLower == '不计收支' ||
      dirLower == '中性交易' ||
      dirLower == 'neutral' ||
      dirLower == 'ignore';

  if (isTransferDir) {
    return (
      type: FinanceTransactionType.transfer,
      isNeutral: true,
      neutralReason: '账户互转 · 不计收支',
    );
  }
  if (isRefundDir || (isRefundSignal && status.contains('退款成功'))) {
    return (
      type: FinanceTransactionType.refund,
      isNeutral: false,
      neutralReason: null,
    );
  }
  if (isExpenseDir) {
    if (isCampusTransfer) {
      return (
        type: FinanceTransactionType.transfer,
        isNeutral: true,
        neutralReason: '账户互转 · 不计收支',
      );
    }
    return (
      type: FinanceTransactionType.expense,
      isNeutral: false,
      neutralReason: null,
    );
  }
  if (isIncomeDir) {
    if (isRefundSignal) {
      return (
        type: FinanceTransactionType.refund,
        isNeutral: false,
        neutralReason: null,
      );
    }
    return (
      type: FinanceTransactionType.income,
      isNeutral: false,
      neutralReason: null,
    );
  }
  if (isNeutralDir) {
    return (
      type: isCampusTransfer
          ? FinanceTransactionType.transfer
          : FinanceTransactionType.expense,
      isNeutral: true,
      neutralReason: isCampusTransfer ? '账户互转 · 不计收支' : '不计收支',
    );
  }

  // 未提供收/支列或为其他文本时，结合金额符号与上下文兜底
  if (amountHintDirection == '收入') {
    return (
      type: isRefundSignal
          ? FinanceTransactionType.refund
          : FinanceTransactionType.income,
      isNeutral: false,
      neutralReason: null,
    );
  }
  if (amountHintDirection == '支出') {
    if (isCampusTransfer) {
      return (
        type: FinanceTransactionType.transfer,
        isNeutral: true,
        neutralReason: '账户互转 · 不计收支',
      );
    }
    return (
      type: FinanceTransactionType.expense,
      isNeutral: false,
      neutralReason: null,
    );
  }

  if (isCampusTransfer) {
    return (
      type: FinanceTransactionType.transfer,
      isNeutral: true,
      neutralReason: '账户互转 · 不计收支',
    );
  }

  // 无符号通用表格（如纯正数列表）：根据分类/摘要判断收入或默认支出
  final combinedHint = '$rawCategory ${itemDescription ?? ''} ${note ?? ''}'
      .toLowerCase();
  if (combinedHint.contains('工资') ||
      combinedHint.contains('奖金') ||
      combinedHint.contains('薪资') ||
      combinedHint.contains('报销') ||
      combinedHint.contains('分红') ||
      combinedHint.contains('利息') ||
      combinedHint.contains('salary') ||
      combinedHint.contains('payroll')) {
    return (
      type: FinanceTransactionType.income,
      isNeutral: false,
      neutralReason: null,
    );
  }
  if (isRefundSignal) {
    return (
      type: FinanceTransactionType.refund,
      isNeutral: false,
      neutralReason: null,
    );
  }

  return (
    type: FinanceTransactionType.expense,
    isNeutral: false,
    neutralReason: null,
  );
}

String? _matchTargetPaymentMethodUuid({
  required String? rawTargetPaymentMethod,
  required List<FinancePaymentMethod> paymentMethods,
}) {
  if (rawTargetPaymentMethod == null ||
      rawTargetPaymentMethod.trim().isEmpty ||
      paymentMethods.isEmpty) {
    return null;
  }
  return _matchPaymentMethodByText(
    rawTargetPaymentMethod.trim(),
    paymentMethods,
  );
}

String? _matchTargetCampusMethodUuid(
  List<FinancePaymentMethod> paymentMethods,
) {
  for (final method in paymentMethods) {
    final name = method.name.trim().toLowerCase();
    if (name.contains('校园卡') ||
        name.contains('一卡通') ||
        name.contains('饭卡') ||
        name.contains('餐卡')) {
      return method.uuid;
    }
  }
  return null;
}

/// 识别从银行卡/零钱等账户向校园卡充值的资金转移，避免与校园卡内实际消费重复计入支出。
bool _isCampusCardTransfer({
  required String rawCategory,
  required String? merchant,
  required String? itemDescription,
  required String? note,
}) {
  final combined = [
    rawCategory,
    merchant ?? '',
    itemDescription ?? '',
    note ?? '',
  ].join(' ').toLowerCase();

  const directKeywords = [
    '校园卡充值',
    '校园一卡通充值',
    '一卡通充值',
    '饭卡充值',
    '餐卡充值',
    '校园卡圈存',
    '一卡通圈存',
    '校园卡转账',
  ];
  for (final keyword in directKeywords) {
    if (combined.contains(keyword)) return true;
  }

  final hasCampusSubject =
      combined.contains('校园卡') ||
      combined.contains('一卡通') ||
      combined.contains('饭卡') ||
      combined.contains('餐卡') ||
      combined.contains('完美校园') ||
      combined.contains('易校园');
  final hasTransferAction =
      combined.contains('充值') ||
      combined.contains('圈存') ||
      combined.contains('转账');
  return hasCampusSubject && hasTransferAction;
}

String? _matchPaymentMethodUuid({
  required FinanceBillPlatform platform,
  required String? rawPaymentMethod,
  required List<FinancePaymentMethod> paymentMethods,
}) {
  if (paymentMethods.isEmpty) return null;

  if (rawPaymentMethod != null && rawPaymentMethod.isNotEmpty) {
    final matched = _matchPaymentMethodByText(rawPaymentMethod, paymentMethods);
    if (matched != null) return matched;
  }

  // 3. 平台兜底
  final (fallbackSystemUuid, fallbackName) = switch (platform) {
    FinanceBillPlatform.wechat => ('finance-system-payment-wechat', '微信'),
    FinanceBillPlatform.alipay => ('finance-system-payment-alipay', '支付宝'),
    FinanceBillPlatform.bank ||
    FinanceBillPlatform.unionpay => ('finance-system-payment-bank', '银行卡'),
    FinanceBillPlatform.thirdPartyApp ||
    FinanceBillPlatform.generic => ('', ''),
  };
  if (fallbackSystemUuid.isNotEmpty) {
    final found = _findMethodBySystemOrName(
      paymentMethods,
      fallbackSystemUuid,
      fallbackName,
    );
    if (found != null) return found;
  }
  return paymentMethods.first.uuid;
}

String? _matchPaymentMethodByText(
  String rawPaymentMethod,
  List<FinancePaymentMethod> paymentMethods,
) {
  final lower = rawPaymentMethod.toLowerCase();
  // 1. 精确或包含用户自定义/系统付款方式名称
  for (final method in paymentMethods) {
    final name = method.name.trim().toLowerCase();
    if (name.isNotEmpty && (lower == name || lower.contains(name))) {
      return method.uuid;
    }
  }
  // 2. 常见渠道关键词映射
  if (lower.contains('零钱') ||
      lower.contains('微信') ||
      lower.contains('wechat')) {
    final wechat = _findMethodBySystemOrName(
      paymentMethods,
      'finance-system-payment-wechat',
      '微信',
    );
    if (wechat != null) return wechat;
  }
  if (lower.contains('花呗') ||
      lower.contains('余额宝') ||
      lower.contains('支付宝') ||
      lower.contains('alipay')) {
    final alipay = _findMethodBySystemOrName(
      paymentMethods,
      'finance-system-payment-alipay',
      '支付宝',
    );
    if (alipay != null) return alipay;
  }
  if (lower.contains('现金') || lower.contains('cash')) {
    final cash = _findMethodBySystemOrName(
      paymentMethods,
      'finance-system-payment-cash',
      '现金',
    );
    if (cash != null) return cash;
  }
  if (lower.contains('信用卡') ||
      lower.contains('贷记卡') ||
      lower.contains('credit') ||
      lower.contains('visa') ||
      lower.contains('mastercard')) {
    final credit = _findMethodBySystemOrName(
      paymentMethods,
      'finance-system-payment-credit',
      '信用卡',
    );
    if (credit != null) return credit;
  }
  if (lower.contains('银行') ||
      lower.contains('储蓄卡') ||
      lower.contains('借记卡') ||
      lower.contains('银联') ||
      lower.contains('云闪付') ||
      lower.contains('debit') ||
      lower.contains('checking') ||
      lower.contains('savings')) {
    final bank = _findMethodBySystemOrName(
      paymentMethods,
      'finance-system-payment-bank',
      '银行卡',
    );
    if (bank != null) return bank;
  }
  return null;
}

String? _findMethodBySystemOrName(
  List<FinancePaymentMethod> methods,
  String systemUuid,
  String name,
) {
  for (final m in methods) {
    if (m.uuid == systemUuid) return m.uuid;
  }
  for (final m in methods) {
    if (m.name.contains(name)) return m.uuid;
  }
  return null;
}

String? _matchCategoryUuid({
  required FinanceTransactionType type,
  required String rawCategory,
  required String? merchant,
  required String? itemDescription,
  required List<FinanceCategory> categories,
}) {
  final targetCatType = type == FinanceTransactionType.income
      ? FinanceCategoryType.income
      : FinanceCategoryType.expense;
  final scoped = categories.where((c) => c.type == targetCatType).toList();
  if (scoped.isEmpty) return null;

  if (type == FinanceTransactionType.refund) {
    for (final c in scoped) {
      if (c.uuid == 'finance-system-category-refund' || c.name == '退款') {
        return c.uuid;
      }
    }
  }

  final text = [
    rawCategory,
    merchant ?? '',
    itemDescription ?? '',
  ].join(' ').toLowerCase();

  // 1. 优先匹配子分类名称（名称更具体，避免“交通出行”抢先命中父分类“交通”）
  final subcategories = scoped.where((c) => c.parentUuid != null).toList()
    ..sort((a, b) => b.name.length.compareTo(a.name.length));
  for (final c in subcategories) {
    final name = c.name.trim().toLowerCase();
    if (name.length >= 2 && text.contains(name)) {
      return c.uuid;
    }
  }

  // 2. 常见商户/账单分类关键词映射
  const keywordToCategoryNames = <String, List<String>>{
    '外卖': ['外卖', '餐饮'],
    '美团': ['外卖', '餐饮'],
    '饿了么': ['外卖', '餐饮'],
    '咖啡': ['咖啡', '餐饮'],
    '星巴克': ['咖啡', '餐饮'],
    '瑞幸': ['咖啡', '餐饮'],
    '奶茶': ['奶茶', '餐饮'],
    '蜜雪': ['奶茶', '餐饮'],
    '喜茶': ['奶茶', '餐饮'],
    '霸王茶姬': ['奶茶', '餐饮'],
    '餐饮': ['餐饮'],
    '美食': ['餐饮'],
    '食堂': ['餐饮'],
    '餐厅': ['餐饮'],
    '麦当劳': ['餐饮'],
    '肯德基': ['餐饮'],
    '打车': ['打车', '交通'],
    '滴滴': ['打车', '交通'],
    '高德': ['打车', '交通'],
    '地铁': ['公交地铁', '交通'],
    '公交': ['公交地铁', '交通'],
    '乘车': ['公交地铁', '交通'],
    '12306': ['火车飞机', '交通'],
    '铁路': ['火车飞机', '交通'],
    '航空': ['火车飞机', '交通'],
    '机票': ['火车飞机', '交通'],
    '交通': ['交通'],
    '加油': ['加油', '交通'],
    '停车': ['停车', '交通'],
    '单车': ['骑行', '交通'],
    '哈啰': ['骑行', '交通'],
    '淘宝': ['网购', '购物'],
    '天猫': ['网购', '购物'],
    '京东': ['网购', '购物'],
    '拼多多': ['网购', '购物'],
    '超市': ['日用品', '购物'],
    '便利店': ['日用品', '购物'],
    '7-11': ['日用品', '购物'],
    '罗森': ['日用品', '购物'],
    '日用': ['日用品', '购物'],
    '服饰': ['服饰鞋包', '购物'],
    '数码': ['数码', '购物'],
    '苹果': ['数码', '购物'],
    '电影': ['娱乐'],
    '游戏': ['娱乐'],
    '会员': ['娱乐', '订阅'],
    '医院': ['医疗'],
    '药房': ['医疗'],
    '药店': ['医疗'],
    '医疗': ['医疗'],
    '水电': ['水电煤', '住房'],
    '电费': ['水电煤', '住房'],
    '房租': ['房租', '住房'],
    '工资': ['工资'],
    '奖金': ['奖金'],
    '红包': ['红包', '人情'],
    '理财': ['理财收益', '其他'],
    '利息': ['利息收益', '其他'],
  };

  for (final entry in keywordToCategoryNames.entries) {
    if (text.contains(entry.key)) {
      for (final targetName in entry.value) {
        for (final c in scoped) {
          if (c.name.contains(targetName)) return c.uuid;
        }
      }
    }
  }

  // 3. 匹配一级分类名称
  final topCategories = scoped.where((c) => c.parentUuid == null).toList()
    ..sort((a, b) => b.name.length.compareTo(a.name.length));
  for (final c in topCategories) {
    final name = c.name.trim().toLowerCase();
    if (name.length >= 2 && text.contains(name)) {
      return c.uuid;
    }
  }

  // 4. 兜底到"其他"分类
  for (final c in scoped) {
    if (c.name == '其他') return c.uuid;
  }
  return scoped.first.uuid;
}

String? _findDuplicateReason({
  required FinanceTransactionType type,
  required int amountMinor,
  required String transactionDate,
  required int occurredAt,
  required String merchant,
  required String? orderId,
  required List<FinanceTransaction> existing,
}) {
  final normalizedMerchant = merchant.trim().toLowerCase();
  for (final tx in existing) {
    if (tx.type != type ||
        tx.amountMinor != amountMinor ||
        tx.transactionDate != transactionDate) {
      continue;
    }
    if (orderId != null &&
        orderId.isNotEmpty &&
        tx.note?.contains(orderId) == true) {
      return '已导入过该交易单号';
    }
    final existingOccurredAt = tx.occurredAt;
    if (existingOccurredAt != null &&
        (existingOccurredAt - occurredAt).abs() <= 120000) {
      return '已存在相同时间与金额的账单';
    }
    final existingMerchant = tx.merchant?.trim().toLowerCase() ?? '';
    if (normalizedMerchant.isNotEmpty &&
        existingMerchant.isNotEmpty &&
        normalizedMerchant == existingMerchant) {
      return '已存在同日同商户同金额账单';
    }
  }
  return null;
}
