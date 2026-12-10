import 'dart:convert';

Future<dynamic> decodeJsonInWorker(String source) async => jsonDecode(source);

Future<String> encodeJsonInWorker(Object? value) async => jsonEncode(value);

void disposeAsyncJsonWorker({bool onlyIfIdle = true}) {}
