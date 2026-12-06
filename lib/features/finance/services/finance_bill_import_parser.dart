import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:charset/charset.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

import '../models/finance_models.dart';
import 'finance_repository.dart';
import '../../../utils/text_utils.dart';

part 'finance_bill_import_parser/format_readers.dart';
part 'finance_bill_import_parser/classification_and_matching.dart';

/// 支持导入的第三方账单平台。
enum FinanceBillPlatform {
  wechat,
  alipay,
  bank,
  unionpay,
  thirdPartyApp,
  generic;

  String get label => switch (this) {
    FinanceBillPlatform.wechat => '微信账单',
    FinanceBillPlatform.alipay => '支付宝账单',
    FinanceBillPlatform.bank => '银行账单',
    FinanceBillPlatform.unionpay => '云闪付账单',
    FinanceBillPlatform.thirdPartyApp => '记账软件账单',
    FinanceBillPlatform.generic => '通用账单',
  };
}

/// 解析后的单条账单预览项，确认后可转换为 [FinanceTransaction] 写入账本。
class FinanceBillImportItem {
  final String id;
  final FinanceBillPlatform platform;
  FinanceTransactionType type;
  final int amountMinor;
  final String transactionDate;
  final int occurredAt;
  final int timezoneOffsetMinutes;
  final String merchant;
  final String? itemDescription;
  final String? rawCategory;
  final String? rawPaymentMethod;
  final String? status;
  final String? orderId;
  final String? note;
  final bool isNeutral;
  final String? neutralReason;
  final bool isDuplicate;
  final String? duplicateReason;
  bool selected;
  String? categoryUuid;
  String? paymentMethodUuid;
  String? targetPaymentMethodUuid;

  FinanceBillImportItem({
    String? id,
    required this.platform,
    required this.type,
    required this.amountMinor,
    required this.transactionDate,
    required this.occurredAt,
    required this.timezoneOffsetMinutes,
    required this.merchant,
    this.itemDescription,
    this.rawCategory,
    this.rawPaymentMethod,
    this.status,
    this.orderId,
    this.note,
    this.isNeutral = false,
    this.neutralReason,
    this.isDuplicate = false,
    this.duplicateReason,
    bool? selected,
    this.categoryUuid,
    this.paymentMethodUuid,
    this.targetPaymentMethodUuid,
  }) : id = id ?? const Uuid().v4(),
       selected =
           selected ??
           ((!isNeutral || type == FinanceTransactionType.transfer) &&
               !isDuplicate);

  /// 组合用于展示和落库的备注信息，避免重复拼接相同文本。
  String? buildCombinedNote() {
    final parts = <String>[];
    final desc = itemDescription?.trim();
    final extraNote = note?.trim();
    if (desc != null && desc.isNotEmpty && desc != '/' && desc != merchant) {
      parts.add(desc);
    }
    if (extraNote != null &&
        extraNote.isNotEmpty &&
        extraNote != '/' &&
        extraNote != desc &&
        extraNote != merchant) {
      parts.add(extraNote);
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  FinanceTransaction toTransaction() {
    return FinanceTransaction(
      type: type,
      amountMinor: amountMinor,
      categoryUuid: categoryUuid,
      paymentMethodUuid: paymentMethodUuid,
      targetPaymentMethodUuid: type == FinanceTransactionType.transfer
          ? targetPaymentMethodUuid
          : null,
      transactionDate: transactionDate,
      occurredAt: occurredAt,
      timezoneOffsetMinutes: timezoneOffsetMinutes,
      merchant: AppTextUtils.trimToNull(merchant),
      note: buildCombinedNote(),
      source: FinanceEntrySource.import,
    );
  }
}

/// 账单文件解析结果。
class FinanceBillParseResult {
  final FinanceBillPlatform platform;
  final List<FinanceBillImportItem> items;
  final int skippedStatusCount;
  final int neutralCount;
  final int duplicateCount;
  final List<String> warnings;

  const FinanceBillParseResult({
    required this.platform,
    required this.items,
    this.skippedStatusCount = 0,
    this.neutralCount = 0,
    this.duplicateCount = 0,
    this.warnings = const [],
  });
}

/// 多平台、多格式账单解析器（支持微信/支付宝/银行流水/云闪付/记账软件/通用表格，格式涵盖 CSV/TSV/XLSX/JSON/OFX/QFX/QIF）。
class FinanceBillImportParser {
  static const Set<String> _closedStatuses = {
    '交易关闭',
    '已关闭',
    '等待付款',
    '未支付',
    '支付失败',
    '已撤销',
    '待付款',
    '已取消',
    '失败',
    'cancelled',
    'canceled',
    'failed',
    'closed',
  };

  /// 从文件字节解析账单并完成分类、付款方式自动匹配与重复检测。
  static FinanceBillParseResult parseBytes(
    Uint8List bytes, {
    required String fileName,
    required List<FinanceCategory> categories,
    required List<FinancePaymentMethod> paymentMethods,
    List<FinanceTransaction> existingTransactions = const [],
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('账单文件内容为空');
    }
    final lowerName = fileName.trim().toLowerCase();
    FinanceBillPlatform? hintedPlatform;
    final List<List<String>> rows;

    if (lowerName.endsWith('.xlsx') || _looksLikeZip(bytes)) {
      final sheets = _parseXlsxSheets(bytes);
      for (final sheetRows in sheets) {
        if (_findHeaderRowIndex(sheetRows) >= 0) {
          return parseRows(
            sheetRows,
            categories: categories,
            paymentMethods: paymentMethods,
            existingTransactions: existingTransactions,
          );
        }
      }
      rows = sheets.isNotEmpty ? sheets.first : const [];
    } else {
      final text = _decodeTextBytes(bytes);
      final trimmed = text.trimLeft();
      if (lowerName.endsWith('.json') ||
          trimmed.startsWith('{') ||
          trimmed.startsWith('[')) {
        final jsonParsed = _parseJsonRows(text);
        rows = jsonParsed.rows;
        hintedPlatform = jsonParsed.platform;
      } else if (lowerName.endsWith('.qif') ||
          trimmed.toUpperCase().startsWith('!TYPE:') ||
          trimmed.toUpperCase().startsWith('!ACCOUNT')) {
        rows = _parseQifRows(text);
        hintedPlatform = FinanceBillPlatform.bank;
      } else if (lowerName.endsWith('.ofx') ||
          lowerName.endsWith('.qfx') ||
          _looksLikeOfx(trimmed)) {
        rows = _parseOfxRows(text);
        hintedPlatform = FinanceBillPlatform.bank;
      } else if (lowerName.endsWith('.tsv')) {
        rows = parseCsv(text, delimiter: '\t');
      } else {
        rows = parseDelimitedText(text);
      }
    }

    return parseRows(
      rows,
      categories: categories,
      paymentMethods: paymentMethods,
      existingTransactions: existingTransactions,
      hintedPlatform: hintedPlatform,
    );
  }

  /// 从二维表格行解析账单，便于测试与不同文件容器复用。
  static FinanceBillParseResult parseRows(
    List<List<String>> rows, {
    required List<FinanceCategory> categories,
    required List<FinancePaymentMethod> paymentMethods,
    List<FinanceTransaction> existingTransactions = const [],
    FinanceBillPlatform? hintedPlatform,
  }) {
    var detectedPlatform = hintedPlatform;
    var headerIndex = -1;
    Map<String, int> columns = const {};

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i].map((cell) => cell.trim()).toList();
      final joined = row.join(' ');
      detectedPlatform ??= _detectPlatformFromBanner(joined);
      final candidateColumns = _matchHeaderColumns(row);
      if (candidateColumns != null) {
        headerIndex = i;
        columns = candidateColumns;
        break;
      }
    }

    if (headerIndex < 0) {
      throw const FormatException(
        '未识别到有效的账单表头，请确认文件包含「交易时间/日期」和「金额」列，或上传微信、支付宝、银行、记账软件导出的 CSV / XLSX / JSON / OFX / QIF 文件',
      );
    }

    final platform = detectedPlatform ?? _inferPlatformFromColumns(columns);
    final activeCategories = categories.where((c) => !c.isArchived).toList();
    final activeMethods = paymentMethods.where((m) => !m.isArchived).toList();
    final effectiveCategories = activeCategories.isNotEmpty
        ? activeCategories
        : categories;
    final effectiveMethods = activeMethods.isNotEmpty
        ? activeMethods
        : paymentMethods;

    final existingActive = existingTransactions
        .where((t) => !t.isDeleted)
        .toList();
    final seenOrderIds = <String>{};
    final items = <FinanceBillImportItem>[];
    final warnings = <String>[];
    var skippedStatusCount = 0;
    var neutralCount = 0;
    var duplicateCount = 0;
    final tzOffset = DateTime.now().timeZoneOffset.inMinutes;

    // 预扫描单列金额是否包含明确负号，以便在缺少“收/支”列时判断正数是否代表收入
    final hasAnyNegativeSingleAmount = _hasAnyNegativeAmount(
      rows,
      startIndex: headerIndex + 1,
      amountCol: columns['amount'],
    );

    for (var i = headerIndex + 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.every((c) => c.trim().isEmpty)) continue;

      final timeRaw = _cell(row, columns['time']);
      final timeOfDayRaw = _cell(row, columns['timeOfDay']);
      final combinedTimeRaw =
          (timeRaw.isNotEmpty &&
              timeOfDayRaw.isNotEmpty &&
              !timeRaw.contains(':'))
          ? '$timeRaw $timeOfDayRaw'
          : timeRaw;

      final amountRaw = _cell(row, columns['amount']);
      final incomeAmountRaw = _cell(row, columns['incomeAmount']);
      final expenseAmountRaw = _cell(row, columns['expenseAmount']);
      if (combinedTimeRaw.isEmpty &&
          amountRaw.isEmpty &&
          incomeAmountRaw.isEmpty &&
          expenseAmountRaw.isEmpty) {
        continue;
      }

      final parsedTime = _parseDateTime(combinedTimeRaw);
      if (parsedTime == null) {
        // 跳过文件末尾的统计或提示行
        continue;
      }

      final status = _cell(row, columns['status']);
      if (_isClosedStatus(status)) {
        skippedStatusCount++;
        continue;
      }

      final resolvedAmount = _resolveAmountAndHintedDirection(
        amountRaw: amountRaw,
        incomeAmountRaw: incomeAmountRaw,
        expenseAmountRaw: expenseAmountRaw,
        hasAnyNegativeSingleAmount: hasAnyNegativeSingleAmount,
      );
      if (resolvedAmount == null || resolvedAmount.amountMinor <= 0) {
        skippedStatusCount++;
        continue;
      }

      final direction = _cell(row, columns['direction']);
      final rawCategory = _cell(row, columns['category']);
      final merchant = _cleanPlaceholder(_cell(row, columns['merchant']));
      final itemDescription = _cleanPlaceholder(_cell(row, columns['item']));
      final rawPaymentMethod = _cleanPlaceholder(
        _cell(row, columns['payment']),
      );
      final rawTargetPaymentMethod = _cleanPlaceholder(
        _cell(row, columns['targetPayment']),
      );
      final orderId = _cleanPlaceholder(_cell(row, columns['orderId']));
      final note = _cleanPlaceholder(_cell(row, columns['note']));

      final typeResolution = _resolveType(
        direction: direction,
        amountHintDirection: resolvedAmount.hintDirection,
        status: status,
        rawCategory: rawCategory,
        merchant: merchant,
        itemDescription: itemDescription,
        note: note,
      );

      final txDate = dateKey(parsedTime);
      final occurredAt = parsedTime.millisecondsSinceEpoch;

      final categoryUuid = _matchCategoryUuid(
        type: typeResolution.type,
        rawCategory: rawCategory,
        merchant: merchant,
        itemDescription: itemDescription,
        categories: effectiveCategories,
      );
      final paymentMethodUuid = _matchPaymentMethodUuid(
        platform: platform,
        rawPaymentMethod: rawPaymentMethod,
        paymentMethods: effectiveMethods,
      );
      final targetPaymentMethodUuid =
          typeResolution.type == FinanceTransactionType.transfer
          ? (_matchTargetPaymentMethodUuid(
                  rawTargetPaymentMethod: rawTargetPaymentMethod,
                  paymentMethods: effectiveMethods,
                ) ??
                _matchTargetCampusMethodUuid(effectiveMethods))
          : null;

      String? duplicateReason;
      if (orderId != null && !seenOrderIds.add(orderId)) {
        duplicateReason = '文件内重复交易单号';
      } else {
        duplicateReason = _findDuplicateReason(
          type: typeResolution.type,
          amountMinor: resolvedAmount.amountMinor,
          transactionDate: txDate,
          occurredAt: occurredAt,
          merchant: merchant ?? '',
          orderId: orderId,
          existing: existingActive,
        );
      }

      final isDuplicate = duplicateReason != null;
      if (typeResolution.isNeutral) neutralCount++;
      if (isDuplicate) duplicateCount++;

      items.add(
        FinanceBillImportItem(
          platform: platform,
          type: typeResolution.type,
          amountMinor: resolvedAmount.amountMinor,
          transactionDate: txDate,
          occurredAt: occurredAt,
          timezoneOffsetMinutes: tzOffset,
          merchant:
              merchant ??
              itemDescription ??
              (rawCategory.isEmpty ? '未命名商户' : rawCategory),
          itemDescription: itemDescription,
          rawCategory: rawCategory.isEmpty ? null : rawCategory,
          rawPaymentMethod: rawPaymentMethod,
          status: status.isEmpty ? null : status,
          orderId: orderId,
          note: note,
          isNeutral: typeResolution.isNeutral,
          neutralReason: typeResolution.neutralReason,
          isDuplicate: isDuplicate,
          duplicateReason: duplicateReason,
          categoryUuid: categoryUuid,
          paymentMethodUuid: paymentMethodUuid,
          targetPaymentMethodUuid: targetPaymentMethodUuid,
        ),
      );
    }

    if (items.isEmpty) {
      warnings.add('未解析到可导入的有效账单记录');
    }

    return FinanceBillParseResult(
      platform: platform,
      items: items,
      skippedStatusCount: skippedStatusCount,
      neutralCount: neutralCount,
      duplicateCount: duplicateCount,
      warnings: warnings,
    );
  }

  /// 自动识别分隔符（逗号 / 制表符 / 分号）的表格文本解析器。
  static List<List<String>> parseDelimitedText(String input) =>
      _parseDelimitedText(input);

  /// RFC 4180 兼容的分隔符文本解析器，支持引号转义与字段内换行。
  static List<List<String>> parseCsv(String input, {String delimiter = ','}) =>
      _parseCsv(input, delimiter: delimiter);

  static int _findHeaderRowIndex(List<List<String>> rows) {
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i].map((cell) => cell.trim()).toList();
      if (_matchHeaderColumns(row) != null) return i;
    }
    return -1;
  }

  static FinanceBillPlatform? _detectPlatformFromBanner(String joined) {
    final lower = joined.toLowerCase();
    if (joined.contains('微信支付') || lower.contains('wechat')) {
      return FinanceBillPlatform.wechat;
    }
    if (joined.contains('支付宝') || lower.contains('alipay')) {
      return FinanceBillPlatform.alipay;
    }
    if (joined.contains('云闪付') ||
        joined.contains('中国银联') ||
        lower.contains('unionpay')) {
      return FinanceBillPlatform.unionpay;
    }
    const appKeywords = [
      '钱迹',
      '随手记',
      '鲨鱼记账',
      '挖财',
      '网易有钱',
      '一木记账',
      'icost',
      'timi',
      'bluecoins',
      'qianji',
    ];
    for (final k in appKeywords) {
      if (lower.contains(k)) return FinanceBillPlatform.thirdPartyApp;
    }
    const bankKeywords = [
      '招商银行',
      '工商银行',
      '建设银行',
      '农业银行',
      '中国银行',
      '交通银行',
      '浦发银行',
      '中信银行',
      '平安银行',
      '兴业银行',
      '广发银行',
      '民生银行',
      '光大银行',
      '邮储银行',
      '银行对账单',
      '银行交易流水',
      '交易流水明细',
      '活期明细',
    ];
    for (final k in bankKeywords) {
      if (joined.contains(k)) return FinanceBillPlatform.bank;
    }
    return null;
  }

  static Map<String, int>? _matchHeaderColumns(List<String> row) {
    final map = <String, int>{};
    for (var i = 0; i < row.length; i++) {
      final raw = row[i].replaceAll(_rxCached5_6, '');
      if (raw.isEmpty) continue;
      final lower = raw.toLowerCase();

      // 日期/时间列
      if (raw == '交易时间' ||
          raw == '付款时间' ||
          raw == '交易创建时间' ||
          raw == '记账时间' ||
          raw == '消费时间' ||
          lower == 'datetime' ||
          lower == 'timestamp' ||
          lower == 'createdat') {
        if (map.containsKey('time') && !map.containsKey('timeOfDay')) {
          map['timeOfDay'] = i;
        } else {
          map.putIfAbsent('time', () => i);
        }
      } else if (raw == '日期' ||
          raw == '交易日期' ||
          raw == '记账日期' ||
          raw == '发生日期' ||
          raw == '账单日期' ||
          raw == '时间' ||
          lower == 'date' ||
          lower == 'time' ||
          lower == 'transactiondate' ||
          lower == 'postingdate' ||
          lower == 'transdate') {
        if (!map.containsKey('time')) {
          map['time'] = i;
        } else if ((raw == '时间' || lower == 'time') &&
            !map.containsKey('timeOfDay')) {
          map['timeOfDay'] = i;
        } else if ((raw == '日期' ||
                raw == '交易日期' ||
                raw == '记账日期' ||
                raw == '发生日期' ||
                lower == 'date' ||
                lower == 'transactiondate' ||
                lower == 'postingdate' ||
                lower == 'transdate') &&
            !map.containsKey('timeOfDay')) {
          map['timeOfDay'] = map['time']!;
          map['time'] = i;
        }
      } else if (raw == '收/支' ||
          raw == '收支' ||
          raw == '收支类型' ||
          raw == '收支方向' ||
          raw == '记账类型' ||
          raw == '借/贷' ||
          raw == '借贷标志' ||
          lower == 'direction' ||
          lower == 'drcr' ||
          lower == 'type') {
        map['direction'] = i;
      } else if (raw == '收入金额' ||
          raw == '存入金额' ||
          raw == '贷方发生额' ||
          raw == '贷方金额' ||
          raw == '收入' ||
          raw == '收入(元)' ||
          raw == '收入（元）' ||
          lower == 'credit' ||
          lower == 'deposit' ||
          lower == 'inflow') {
        map['incomeAmount'] = i;
      } else if (raw == '支出金额' ||
          raw == '支取金额' ||
          raw == '借方发生额' ||
          raw == '借方金额' ||
          raw == '支出' ||
          raw == '支出(元)' ||
          raw == '支出（元）' ||
          lower == 'debit' ||
          lower == 'withdrawal' ||
          lower == 'outflow') {
        map['expenseAmount'] = i;
      } else if (raw == '金额(元)' ||
          raw == '金额（元）' ||
          raw == '金额' ||
          raw == '交易金额' ||
          raw == '交易金额(元)' ||
          raw == '交易金额（元）' ||
          raw == '发生额' ||
          raw == '记账金额' ||
          raw == '实付金额' ||
          lower == 'amount' ||
          lower == 'total' ||
          lower == 'value' ||
          lower == 'money') {
        map.putIfAbsent('amount', () => i);
      } else if (raw == '交易分类' ||
          raw == '分类' ||
          raw == '类别' ||
          raw == '账目分类' ||
          raw == '一级分类' ||
          lower == 'category') {
        map.putIfAbsent('category', () => i);
      } else if (raw == '交易类型' || raw == '类型' || raw == '业务类型') {
        map.putIfAbsent('category', () => i);
        map.putIfAbsent('direction', () => i);
      } else if (raw == '交易对方' ||
          raw == '商户' ||
          raw == '商户名称' ||
          raw == '商家' ||
          raw == '交易对象' ||
          raw == '对方户名' ||
          raw == '对方账号名称' ||
          lower == 'merchant' ||
          lower == 'payee' ||
          lower == 'counterparty') {
        map.putIfAbsent('merchant', () => i);
      } else if (raw == '商品' ||
          raw == '商品说明' ||
          raw == '商品名称' ||
          raw == '交易摘要' ||
          raw == '摘要' ||
          raw == '内容' ||
          raw == '项目' ||
          lower == 'description' ||
          lower == 'item' ||
          lower == 'title' ||
          lower == 'summary' ||
          lower == 'name') {
        map.putIfAbsent('item', () => i);
      } else if (raw == '支付方式' ||
          raw == '收/付款方式' ||
          raw == '付款方式' ||
          raw == '账户' ||
          raw == '账户1' ||
          raw == '转出账户' ||
          raw == '交易账户' ||
          raw == '卡号' ||
          raw == '交易卡号' ||
          lower == 'account' ||
          lower == 'payment' ||
          lower == 'paymentmethod' ||
          lower == 'card') {
        map.putIfAbsent('payment', () => i);
      } else if (raw == '账户2' ||
          raw == '转入账户' ||
          raw == '目标账户' ||
          raw == '对方账户' ||
          lower == 'targetaccount' ||
          lower == 'toaccount') {
        map.putIfAbsent('targetPayment', () => i);
      } else if (raw == '当前状态' ||
          raw == '交易状态' ||
          raw == '状态' ||
          lower == 'status' ||
          lower == 'state') {
        map.putIfAbsent('status', () => i);
      } else if (raw == '交易单号' ||
          raw == '交易订单号' ||
          raw == '交易号' ||
          raw == '订单号' ||
          raw == '流水号' ||
          raw == '交易流水号' ||
          lower == 'orderid' ||
          lower == 'transactionid' ||
          lower == 'fitid' ||
          lower == 'id') {
        map.putIfAbsent('orderId', () => i);
      } else if (raw == '备注' ||
          raw == '附言' ||
          raw == '交易附言' ||
          raw == '说明' ||
          raw == '标签' ||
          lower == 'note' ||
          lower == 'notes' ||
          lower == 'memo' ||
          lower == 'remark' ||
          lower == 'comment' ||
          lower == 'tag') {
        map.putIfAbsent('note', () => i);
      }
    }

    final hasAmount =
        map.containsKey('amount') ||
        map.containsKey('incomeAmount') ||
        map.containsKey('expenseAmount');
    if (map.containsKey('time') && hasAmount) {
      return map;
    }
    return null;
  }

  static FinanceBillPlatform _inferPlatformFromColumns(
    Map<String, int> columns,
  ) {
    if (columns.containsKey('incomeAmount') ||
        columns.containsKey('expenseAmount')) {
      return FinanceBillPlatform.bank;
    }
    if (columns.containsKey('targetPayment')) {
      return FinanceBillPlatform.thirdPartyApp;
    }
    if (columns.containsKey('status') && columns.containsKey('orderId')) {
      return columns.containsKey('category')
          ? FinanceBillPlatform.wechat
          : FinanceBillPlatform.alipay;
    }
    return FinanceBillPlatform.generic;
  }

  static String _cell(List<String> row, int? index) {
    if (index == null || index < 0 || index >= row.length) return '';
    return row[index].trim();
  }

  static String? _cleanPlaceholder(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == '/' || trimmed == '-') return null;
    return trimmed;
  }

  static bool _isClosedStatus(String status) {
    if (status.isEmpty) return false;
    final lower = status.toLowerCase();
    for (final closed in _closedStatuses) {
      if (lower.contains(closed.toLowerCase())) return true;
    }
    return false;
  }

  static DateTime? _parseDateTime(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;

    // 1. 处理 Excel 序列号日期
    final serial = double.tryParse(value);
    if (serial != null) {
      if (serial > 20000 && serial < 100000) {
        final days = serial.floor();
        final msOfDay = ((serial - days) * 86400000).round();
        return DateTime(
          1899,
          12,
          30,
        ).add(Duration(days: days, milliseconds: msOfDay));
      }
      // Unix 时间戳（秒或毫秒）
      if (serial >= 1000000000000 && serial <= 9999999999999) {
        return DateTime.fromMillisecondsSinceEpoch(serial.round());
      }
      if (serial >= 1000000000 &&
          serial <= 9999999999 &&
          !value.contains('.')) {
        return DateTime.fromMillisecondsSinceEpoch(serial.round() * 1000);
      }
    }

    // 2. 紧凑数字格式（银行流水 / OFX 常见：20261110 或 20261110123000）
    final ofxOrCompact = _rxCached5_7.firstMatch(value);
    if (ofxOrCompact != null &&
        !value.contains('-') &&
        !value.contains('/') &&
        !value.contains('.')) {
      final year = int.parse(ofxOrCompact.group(1)!);
      final month = int.parse(ofxOrCompact.group(2)!);
      final day = int.parse(ofxOrCompact.group(3)!);
      final hour = int.tryParse(ofxOrCompact.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(ofxOrCompact.group(5) ?? '0') ?? 0;
      final second = int.tryParse(ofxOrCompact.group(6) ?? '0') ?? 0;
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime(year, month, day, hour, minute, second);
      }
    }

    // 3. 中文日期格式：2026年11月10日 12:30:00
    final cnMatch = _rxCached5_8.firstMatch(value);
    if (cnMatch != null) {
      return DateTime(
        int.parse(cnMatch.group(1)!),
        int.parse(cnMatch.group(2)!),
        int.parse(cnMatch.group(3)!),
        int.tryParse(cnMatch.group(4) ?? '0') ?? 0,
        int.tryParse(cnMatch.group(5) ?? '0') ?? 0,
        int.tryParse(cnMatch.group(6) ?? '0') ?? 0,
      );
    }

    // 4. QIF / 美式日期：MM/DD/YYYY 或 MM/DD'YY
    final usMatch = _rxCached5_9.firstMatch(value);
    if (usMatch != null) {
      var year = int.parse(usMatch.group(3)!);
      if (year < 100) year += 2000;
      final month = int.parse(usMatch.group(1)!);
      final day = int.parse(usMatch.group(2)!);
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime(
          year,
          month,
          day,
          int.tryParse(usMatch.group(4) ?? '0') ?? 0,
          int.tryParse(usMatch.group(5) ?? '0') ?? 0,
          int.tryParse(usMatch.group(6) ?? '0') ?? 0,
        );
      }
    }

    // 5. 标准 YYYY-MM-DD / YYYY/MM/DD / YYYY.MM.DD
    final normalized = value.replaceAll('/', '-').replaceAll('.', '-');
    final direct = DateTime.tryParse(normalized);
    if (direct != null) return direct.toLocal();

    final match = _rxCached5_10.firstMatch(normalized);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.tryParse(match.group(4) ?? '0') ?? 0;
    final minute = int.tryParse(match.group(5) ?? '0') ?? 0;
    final second = int.tryParse(match.group(6) ?? '0') ?? 0;
    return DateTime(year, month, day, hour, minute, second);
  }

  static bool _hasAnyNegativeAmount(
    List<List<String>> rows, {
    required int startIndex,
    required int? amountCol,
  }) {
    if (amountCol == null) return false;
    for (var i = startIndex; i < rows.length; i++) {
      final raw = _cell(rows[i], amountCol);
      final parsed = _parseSignedAmountMinor(raw);
      if (parsed != null && parsed.isNegative) return true;
    }
    return false;
  }

  static ({int amountMinor, String hintDirection})?
  _resolveAmountAndHintedDirection({
    required String amountRaw,
    required String incomeAmountRaw,
    required String expenseAmountRaw,
    required bool hasAnyNegativeSingleAmount,
  }) {
    final incomeParsed = _parseSignedAmountMinor(incomeAmountRaw);
    final expenseParsed = _parseSignedAmountMinor(expenseAmountRaw);
    if (incomeParsed != null && incomeParsed.amountMinor > 0) {
      return (amountMinor: incomeParsed.amountMinor, hintDirection: '收入');
    }
    if (expenseParsed != null && expenseParsed.amountMinor > 0) {
      return (amountMinor: expenseParsed.amountMinor, hintDirection: '支出');
    }

    final singleParsed = _parseSignedAmountMinor(amountRaw);
    if (singleParsed == null || singleParsed.amountMinor <= 0) return null;
    if (singleParsed.isNegative) {
      return (amountMinor: singleParsed.amountMinor, hintDirection: '支出');
    }
    if (singleParsed.hasExplicitPlus || hasAnyNegativeSingleAmount) {
      return (amountMinor: singleParsed.amountMinor, hintDirection: '收入');
    }
    return (amountMinor: singleParsed.amountMinor, hintDirection: '');
  }

  static ({int amountMinor, bool isNegative, bool hasExplicitPlus})?
  _parseSignedAmountMinor(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty || cleaned == '-' || cleaned == '--') return null;

    var isNegative = false;
    var hasExplicitPlus = false;
    if (cleaned.startsWith('(') && cleaned.endsWith(')')) {
      isNegative = true;
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    if (cleaned.contains('-')) {
      isNegative = true;
    } else if (cleaned.contains('+')) {
      hasExplicitPlus = true;
    }

    cleaned = cleaned
        .replaceAll(_rxCached5_11, '')
        .replaceAll('¥', '')
        .replaceAll('￥', '')
        .replaceAll('\$', '')
        .replaceAll('€', '')
        .replaceAll('£', '')
        .replaceAll(',', '')
        .replaceAll('元', '')
        .replaceAll('+', '')
        .replaceAll('-', '')
        .trim();
    final minor = parseFinanceAmount(cleaned);
    if (minor == null) return null;
    return (
      amountMinor: minor,
      isNegative: isNegative,
      hasExplicitPlus: hasExplicitPlus,
    );
  }
}

// Cached RegExp patterns
final RegExp _rxCached5_6 = RegExp(r'\s+');
final RegExp _rxCached5_7 = RegExp(
  r'^(\d{4})(\d{2})(\d{2})(?:(\d{2})(\d{2})(\d{2})?)?',
);
final RegExp _rxCached5_8 = RegExp(
  r'^(\d{4})年(\d{1,2})月(\d{1,2})日(?:\s*(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?',
);
final RegExp _rxCached5_9 = RegExp(
  r"^(\d{1,2})/(\d{1,2})[/'](\d{2,4})(?:\s+(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?$",
);
final RegExp _rxCached5_10 = RegExp(
  r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T\s]+(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?',
);
final RegExp _rxCached5_11 = RegExp(
  r'\b(CNY|RMB|USD|HKD|EUR|GBP|JPY)\b',
  caseSensitive: false,
);
