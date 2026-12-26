part of '../finance_bill_import_parser.dart';

bool _looksLikeZip(Uint8List bytes) {
  return bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07);
}

String _decodeTextBytes(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return utf16.decode(bytes.sublist(2));
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return utf16.decode(bytes.sublist(2));
  }
  try {
    return utf8.decode(bytes, allowMalformed: false);
  } on FormatException {
    return gbk.decode(bytes);
  }
}

/// 自动识别分隔符（逗号 / 制表符 / 分号）的表格文本解析器。
List<List<String>> _parseDelimitedText(String input) {
  final delimiter = _detectDelimiter(input);
  return _parseCsv(input, delimiter: delimiter);
}

String _detectDelimiter(String input) {
  final lines = const LineSplitter()
      .convert(input)
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .take(25)
      .toList();
  if (lines.isEmpty) return ',';

  var commaScore = 0;
  var tabScore = 0;
  var semiScore = 0;
  for (final line in lines) {
    commaScore += _countUnquoted(line, ',');
    tabScore += _countUnquoted(line, '\t');
    semiScore += _countUnquoted(line, ';');
  }
  if (tabScore > commaScore && tabScore >= lines.length ~/ 2 + 1) {
    return '\t';
  }
  if (semiScore > commaScore && commaScore == 0 && semiScore >= 2) {
    return ';';
  }
  return ',';
}

int _countUnquoted(String line, String ch) {
  var count = 0;
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      inQuotes = !inQuotes;
    } else if (!inQuotes && c == ch) {
      count++;
    }
  }
  return count;
}

/// RFC 4180 兼容的分隔符文本解析器，支持引号转义与字段内换行。
List<List<String>> _parseCsv(String input, {String delimiter = ','}) {
  final rows = <List<String>>[];
  var currentRow = <String>[];
  final buffer = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        buffer.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == delimiter) {
        currentRow.add(buffer.toString().trim());
        buffer.clear();
      } else if (ch == '\r') {
        if (i + 1 < input.length && input[i + 1] == '\n') {
          i++;
        }
        currentRow.add(buffer.toString().trim());
        buffer.clear();
        rows.add(currentRow);
        currentRow = <String>[];
      } else if (ch == '\n') {
        currentRow.add(buffer.toString().trim());
        buffer.clear();
        rows.add(currentRow);
        currentRow = <String>[];
      } else {
        buffer.write(ch);
      }
    }
  }

  if (buffer.isNotEmpty || currentRow.isNotEmpty) {
    currentRow.add(buffer.toString().trim());
    rows.add(currentRow);
  }
  return rows;
}

List<List<List<String>>> _parseXlsxSheets(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (e) {
    throw FormatException('无法解压 XLSX 账单文件：$e');
  }

  ArchiveFile? sharedStringsFile;
  final sheetFiles = <ArchiveFile>[];
  for (final file in archive.files) {
    if (!file.isFile) continue;
    final lower = file.name.toLowerCase();
    if (lower == 'xl/sharedstrings.xml') {
      sharedStringsFile = file;
    } else if (lower.startsWith('xl/worksheets/sheet') &&
        lower.endsWith('.xml')) {
      sheetFiles.add(file);
    }
  }

  if (sheetFiles.isEmpty) {
    throw const FormatException('XLSX 文件中未找到工作表数据');
  }

  sheetFiles.sort((a, b) {
    final numA = _sheetOrderNumber(a.name);
    final numB = _sheetOrderNumber(b.name);
    return numA.compareTo(numB);
  });

  final sharedStrings = sharedStringsFile != null
      ? _parseSharedStrings(sharedStringsFile.content)
      : const <String>[];

  return sheetFiles
      .map((f) => _parseSingleXlsxSheet(f, sharedStrings))
      .toList();
}

int _sheetOrderNumber(String name) {
  final m = _rxCached5_1.firstMatch(name);
  return m != null ? (int.tryParse(m.group(1)!) ?? 999) : 999;
}

List<List<String>> _parseSingleXlsxSheet(
  ArchiveFile sheetFile,
  List<String> sharedStrings,
) {
  final sheetXml = utf8.decode(sheetFile.content, allowMalformed: true);
  final document = XmlDocument.parse(sheetXml);

  final rows = <List<String>>[];
  for (final rowElement in document.findAllElements('row')) {
    final rowMap = <int, String>{};
    var nextCol = 0;
    var maxCol = -1;

    for (final cell in rowElement.findElements('c')) {
      final ref = cell.getAttribute('r');
      final colIndex = ref != null ? _columnIndexFromRef(ref) : nextCol;
      nextCol = colIndex + 1;
      if (colIndex > maxCol) maxCol = colIndex;

      final type = cell.getAttribute('t');
      var value = '';
      if (type == 's') {
        final rawIdx = cell.getElement('v')?.innerText.trim();
        final idx = rawIdx != null ? int.tryParse(rawIdx) : null;
        if (idx != null && idx >= 0 && idx < sharedStrings.length) {
          value = sharedStrings[idx];
        }
      } else if (type == 'inlineStr') {
        final isEl = cell.getElement('is');
        if (isEl != null) {
          value = isEl.findAllElements('t').map((e) => e.innerText).join();
        }
      } else if (type == 'b') {
        value = cell.getElement('v')?.innerText.trim() == '1'
            ? 'TRUE'
            : 'FALSE';
      } else {
        value = cell.getElement('v')?.innerText ?? '';
      }
      rowMap[colIndex] = value.trim();
    }

    if (maxCol < 0) {
      rows.add(const []);
    } else {
      rows.add(List<String>.generate(maxCol + 1, (i) => rowMap[i] ?? ''));
    }
  }
  return rows;
}

({List<List<String>> rows, FinanceBillPlatform? platform}) _parseJsonRows(
  String text,
) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (e) {
    throw FormatException('JSON 账单格式无效：$e');
  }

  FinanceBillPlatform? platform;
  List<dynamic>? rawList;
  if (decoded is List) {
    rawList = decoded;
  } else if (decoded is Map) {
    final metaStr = [
      decoded['platform']?.toString() ?? '',
      decoded['source']?.toString() ?? '',
      decoded['app']?.toString() ?? '',
    ].join(' ');
    platform = FinanceBillImportParser._detectPlatformFromBanner(metaStr);

    const candidateKeys = [
      'transactions',
      'records',
      'items',
      'bills',
      'data',
      'list',
      'rows',
      'entries',
    ];
    for (final key in candidateKeys) {
      final v = decoded[key];
      if (v is List) {
        rawList = v;
        break;
      }
    }
    if (rawList == null) {
      for (final entry in decoded.entries) {
        if (entry.value is List) {
          rawList = entry.value as List;
          break;
        }
      }
    }
    rawList ??= [decoded];
  }

  if (rawList == null || rawList.isEmpty) {
    return (rows: const [], platform: platform);
  }

  final maps = rawList.whereType<Map>().toList();
  if (maps.isEmpty) {
    // 支持二维数组形式的 JSON，例如 [["时间","金额"], ["2026-11-10","12.5"]]
    final matrix = rawList
        .whereType<List>()
        .map((r) => r.map((c) => c?.toString() ?? '').toList())
        .toList();
    return (rows: matrix, platform: platform);
  }

  final headers = <String>[];
  final headerSet = <String>{};
  for (final m in maps) {
    for (final k in m.keys) {
      final keyStr = k.toString();
      if (headerSet.add(keyStr)) {
        headers.add(keyStr);
      }
    }
  }

  final rows = <List<String>>[headers];
  for (final m in maps) {
    rows.add(
      headers.map((h) {
        final v = m[h];
        return v == null ? '' : v.toString();
      }).toList(),
    );
  }
  return (rows: rows, platform: platform ?? FinanceBillPlatform.generic);
}

List<List<String>> _parseQifRows(String text) {
  final lines = const LineSplitter().convert(text);
  final rows = <List<String>>[
    ['交易时间', '金额', '交易对方', '商品说明', '交易分类', '交易单号', '支付方式', '收/支'],
  ];

  String date = '';
  String amount = '';
  String payee = '';
  String memo = '';
  String category = '';
  String refNum = '';
  String currentAccount = '';

  void flushRecord() {
    if (date.isEmpty && amount.isEmpty) return;
    var direction = '';
    var cleanCategory = category;
    var account = currentAccount;
    if (category.startsWith('[') && category.endsWith(']')) {
      direction = '转账';
      cleanCategory = '转账';
    }
    rows.add([
      date,
      amount,
      payee,
      memo,
      cleanCategory,
      refNum,
      account,
      direction,
    ]);
    date = '';
    amount = '';
    payee = '';
    memo = '';
    category = '';
    refNum = '';
  }

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('!')) {
      final upper = line.toUpperCase();
      if (upper.contains('CCARD')) {
        currentAccount = '信用卡';
      } else if (upper.contains('CASH')) {
        currentAccount = '现金';
      } else if (upper.contains('BANK')) {
        currentAccount = '银行卡';
      }
      continue;
    }
    if (line == '^') {
      flushRecord();
      continue;
    }
    final code = line[0];
    final val = line.substring(1).trim();
    switch (code) {
      case 'D':
        date = val;
      case 'T':
      case 'U':
        if (amount.isEmpty) amount = val;
      case 'P':
        payee = val;
      case 'M':
        memo = val;
      case 'L':
        category = val;
      case 'N':
        refNum = val;
    }
  }
  flushRecord();
  return rows;
}

bool _looksLikeOfx(String trimmed) {
  final upper = trimmed.toUpperCase();
  return upper.contains('<OFX>') || upper.contains('OFXHEADER:');
}

final Map<String, RegExp> _ofxTagPatterns = <String, RegExp>{
  'DTPOSTED': RegExp(r'<DTPOSTED>\s*([^\r\n<]+)', caseSensitive: false),
  'TRNAMT': RegExp(r'<TRNAMT>\s*([^\r\n<]+)', caseSensitive: false),
  'TRNTYPE': RegExp(r'<TRNTYPE>\s*([^\r\n<]+)', caseSensitive: false),
  'NAME': RegExp(r'<NAME>\s*([^\r\n<]+)', caseSensitive: false),
  'MEMO': RegExp(r'<MEMO>\s*([^\r\n<]+)', caseSensitive: false),
  'FITID': RegExp(r'<FITID>\s*([^\r\n<]+)', caseSensitive: false),
};

List<List<String>> _parseOfxRows(String text) {
  final rows = <List<String>>[
    ['交易时间', '金额', '交易对方', '商品说明', '交易类型', '交易单号', '支付方式', '收/支'],
  ];

  final acctTypeMatch = _rxCached5_2.firstMatch(text);
  final acctIdMatch = _rxCached5_3.firstMatch(text);
  var defaultAccount = '银行卡';
  final acctType = acctTypeMatch?.group(1)?.trim().toUpperCase() ?? '';
  if (acctType == 'CREDITCARD' || _rxCached5_4.hasMatch(text)) {
    defaultAccount = '信用卡';
  } else if (acctIdMatch != null) {
    final id = acctIdMatch.group(1)!.trim();
    final tail = id.length > 4 ? id.substring(id.length - 4) : id;
    defaultAccount = '银行卡($tail)';
  }

  final trnBlocks = _rxCached5_5.allMatches(text);

  for (final match in trnBlocks) {
    final block = match.group(1) ?? '';
    String extractTag(String tag) {
      final pattern = _ofxTagPatterns[tag];
      if (pattern == null) return '';
      return pattern.firstMatch(block)?.group(1)?.trim() ?? '';
    }

    final dtPosted = extractTag('DTPOSTED');
    final trnAmt = extractTag('TRNAMT');
    if (dtPosted.isEmpty || trnAmt.isEmpty) continue;

    final trnType = extractTag('TRNTYPE').toUpperCase();
    final name = extractTag('NAME');
    final memo = extractTag('MEMO');
    final fitid = extractTag('FITID');

    var direction = '';
    if (trnType == 'XFER') {
      direction = '转账';
    } else if (trnType == 'DEBIT' ||
        trnType == 'POS' ||
        trnType == 'ATM' ||
        trnType == 'FEE' ||
        trnType == 'PAYMENT') {
      direction = '支出';
    } else if (trnType == 'CREDIT' || trnType == 'DEP' || trnType == 'INT') {
      direction = '收入';
    }

    rows.add([
      dtPosted,
      trnAmt,
      name.isNotEmpty ? name : memo,
      memo,
      trnType,
      fitid,
      defaultAccount,
      direction,
    ]);
  }
  return rows;
}

List<String> _parseSharedStrings(List<int> content) {
  final xmlText = utf8.decode(content, allowMalformed: true);
  final doc = XmlDocument.parse(xmlText);
  return doc
      .findAllElements('si')
      .map((si) => si.findAllElements('t').map((t) => t.innerText).join())
      .toList();
}

int _columnIndexFromRef(String ref) {
  var col = 0;
  for (var i = 0; i < ref.length; i++) {
    final code = ref.codeUnitAt(i);
    if (code >= 65 && code <= 90) {
      col = col * 26 + (code - 64);
    } else if (code >= 97 && code <= 122) {
      col = col * 26 + (code - 96);
    } else {
      break;
    }
  }
  return col > 0 ? col - 1 : 0;
}

final RegExp _rxCached5_1 = RegExp(r'sheet(\d+)\.xml$', caseSensitive: false);
final RegExp _rxCached5_2 = RegExp(
  r'<ACCTTYPE>\s*([^\r\n<]+)',
  caseSensitive: false,
);
final RegExp _rxCached5_3 = RegExp(
  r'<ACCTID>\s*([^\r\n<]+)',
  caseSensitive: false,
);
final RegExp _rxCached5_4 = RegExp(r'<CCSTMTRS>', caseSensitive: false);
final RegExp _rxCached5_5 = RegExp(
  r'<STMTTRN>(.*?)</STMTTRN>',
  caseSensitive: false,
  dotAll: true,
);
