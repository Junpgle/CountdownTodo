import 'package:countdown_todo/utils/async_json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDownAll(() => disposeAsyncJsonWorker(onlyIfIdle: false));

  test(
    'decodeJsonOffload and encodeJsonOffload round-trip small payloads',
    () async {
      final payload = <String, dynamic>{
        'id': '1',
        'items': [1, 2, 3],
      };
      final encoded = await encodeJsonOffload(payload, estimatedItemCount: 3);
      final decoded = await decodeJsonOffload(encoded) as Map<String, dynamic>;
      expect(decoded['id'], '1');
      expect(decoded['items'], [1, 2, 3]);
    },
  );

  test(
    'decodeJsonOffload and encodeJsonOffload round-trip large isolate payloads',
    () async {
      final items = List.generate(
        400,
        (index) => <String, dynamic>{
          'id': 'item-$index',
          'title': 'Sample payload row number $index with padding text',
        },
      );
      final encoded = await encodeJsonOffload(
        items,
        estimatedItemCount: items.length,
      );
      expect(
        encoded.length,
        greaterThanOrEqualTo(kAsyncJsonOffloadThresholdBytes),
      );

      final decoded = await decodeJsonOffload(encoded) as List<dynamic>;
      expect(decoded, hasLength(400));
      expect((decoded.last as Map<String, dynamic>)['id'], 'item-399');
    },
  );

  test(
    'decodeJsonOffload propagates FormatException on malformed large JSON',
    () async {
      final malformed =
          '{"broken":"${'x' * (kAsyncJsonOffloadThresholdBytes + 32)}"';
      await expectLater(
        decodeJsonOffload(malformed),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'persistent worker handles concurrent offloads and respawns after dispose',
    () async {
      final largeItems = List.generate(
        250,
        (i) => <String, dynamic>{
          'id': 'row-$i',
          'payload': 'Concurrent worker verification padding #$i',
        },
      );
      final encoded = await encodeJsonOffload(
        largeItems,
        estimatedItemCount: largeItems.length,
      );
      expect(
        encoded.length,
        greaterThanOrEqualTo(kAsyncJsonOffloadThresholdBytes),
      );

      final decodedList = await Future.wait([
        decodeJsonOffload(encoded),
        decodeJsonOffload(encoded),
        decodeJsonOffload(encoded),
      ]);
      for (final result in decodedList) {
        final list = result as List<dynamic>;
        expect(list, hasLength(250));
        expect((list.first as Map<String, dynamic>)['id'], 'row-0');
      }

      disposeAsyncJsonWorker(onlyIfIdle: false);

      final respawned = await decodeJsonOffload(encoded) as List<dynamic>;
      expect(respawned, hasLength(250));
      expect((respawned.last as Map<String, dynamic>)['id'], 'row-249');
    },
  );

  test(
    'disposeAsyncJsonWorker during startup fails inflight task and recovers',
    () async {
      disposeAsyncJsonWorker(onlyIfIdle: false);
      final largeItems = List.generate(
        250,
        (i) => <String, dynamic>{
          'id': 'startup-$i',
          'payload': 'Startup dispose race payload #$i',
        },
      );
      final encoded = await encodeJsonOffload(
        largeItems,
        estimatedItemCount: largeItems.length,
      );
      disposeAsyncJsonWorker(onlyIfIdle: false);

      final inflightExpectation = expectLater(
        decodeJsonOffload(encoded),
        throwsA(isA<StateError>()),
      );
      disposeAsyncJsonWorker(onlyIfIdle: false);

      await inflightExpectation;

      final recovered = await decodeJsonOffload(encoded) as List<dynamic>;
      expect(recovered, hasLength(250));
      expect((recovered.first as Map<String, dynamic>)['id'], 'startup-0');
    },
  );
}
