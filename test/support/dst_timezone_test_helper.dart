import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';

const String kDstTestTimeZone = 'America/New_York';

typedef _GetenvNative = Pointer<Utf8> Function(Pointer<Utf8> name);
typedef _GetenvDart = Pointer<Utf8> Function(Pointer<Utf8> name);
typedef _SetenvNative = Int32 Function(
  Pointer<Utf8> name,
  Pointer<Utf8> value,
  Int32 overwrite,
);
typedef _SetenvDart = int Function(
  Pointer<Utf8> name,
  Pointer<Utf8> value,
  int overwrite,
);
typedef _UnsetenvNative = Int32 Function(Pointer<Utf8> name);
typedef _UnsetenvDart = int Function(Pointer<Utf8> name);
typedef _TzsetNative = Void Function();
typedef _TzsetDart = void Function();

bool currentProcessObservesUsDst2026() {
  final springHours = DateTime(
    2026,
    3,
    9,
  ).difference(DateTime(2026, 3, 8)).inHours;
  final fallHours = DateTime(
    2026,
    11,
    2,
  ).difference(DateTime(2026, 11, 1)).inHours;
  return springHours == 23 && fallHours == 25;
}

class _PosixTzBindings {
  _PosixTzBindings._(DynamicLibrary lib)
    : getenv = lib.lookupFunction<_GetenvNative, _GetenvDart>('getenv'),
      setenv = lib.lookupFunction<_SetenvNative, _SetenvDart>('setenv'),
      unsetenv = lib.lookupFunction<_UnsetenvNative, _UnsetenvDart>('unsetenv'),
      tzset = lib.lookupFunction<_TzsetNative, _TzsetDart>('tzset');

  static final _PosixTzBindings instance = _PosixTzBindings._(
    DynamicLibrary.process(),
  );

  final _GetenvDart getenv;
  final _SetenvDart setenv;
  final _UnsetenvDart unsetenv;
  final _TzsetDart tzset;

  String? getTz() {
    final namePtr = 'TZ'.toNativeUtf8();
    try {
      final valuePtr = getenv(namePtr);
      if (valuePtr == nullptr) return null;
      return valuePtr.toDartString();
    } finally {
      calloc.free(namePtr);
    }
  }

  void setTz(String? timeZone) {
    final namePtr = 'TZ'.toNativeUtf8();
    Pointer<Utf8>? valuePtr;
    try {
      final status = timeZone == null
          ? unsetenv(namePtr)
          : setenv(namePtr, valuePtr = timeZone.toNativeUtf8(), 1);
      if (status != 0) {
        throw StateError('Failed to update TZ to $timeZone (status $status).');
      }
      tzset();
    } finally {
      if (valuePtr != null) {
        calloc.free(valuePtr);
      }
      calloc.free(namePtr);
    }
  }
}

/// Runs [body] inside the given IANA [timeZone] (defaults to
/// `America/New_York`) on POSIX systems by updating `TZ` via libc and calling
/// `tzset()`, then restores the previous `TZ` in `tearDownAll`.
void runInDstTimeZone(
  void Function() body, {
  String timeZone = kDstTestTimeZone,
}) {
  if (Platform.isMacOS || Platform.isLinux) {
    group('[$timeZone]', () {
      String? previousTz;

      setUpAll(() {
        final posix = _PosixTzBindings.instance;
        previousTz = posix.getTz();
        posix.setTz(timeZone);
        if (timeZone == kDstTestTimeZone) {
          expect(
            currentProcessObservesUsDst2026(),
            isTrue,
            reason:
                'Expected process to observe 2026 US DST after setting '
                'TZ=$timeZone.',
          );
        }
      });

      tearDownAll(() {
        _PosixTzBindings.instance.setTz(previousTz);
      });

      body();
    });
    return;
  }

  group(
    '[$timeZone]',
    body,
    skip: currentProcessObservesUsDst2026()
        ? false
        : 'Dart on Windows ignores the TZ environment variable.',
  );
}
