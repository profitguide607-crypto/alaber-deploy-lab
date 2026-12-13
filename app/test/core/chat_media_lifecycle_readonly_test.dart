import 'dart:typed_data';

import 'package:app/modules/assistant/chat_engine/domain/chat_engine_contract.dart';
import 'package:app/modules/assistant/chat_engine/infrastructure/chat_media_upload.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';

class _MediaPort implements ChatEngineTransport, ChatBinaryTransport {
  final calls = <String>[];
  bool current = true;
  String provider = 'local';
  void Function()? onTicket, onUpload, onCommit;
  @override
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) async {
    calls.add(path);
    if (path.endsWith('/uploads')) {
      onTicket?.call();
      return {
        'provider': provider,
        'id': 'upload-one',
        'upload_path': 'binary-one',
      };
    }
    onCommit?.call();
    return {'saved': true};
  }

  @override
  Future<void> engineUpload(String path, Uint8List bytes) async {
    calls.add('binary');
    onUpload?.call();
  }

  @override
  Future<Uint8List> engineBytes(String path) async => Uint8List(0);
  @override
  Future<Stream<Map<String, dynamic>>> connectEngine(String room) async =>
      const Stream.empty();
  @override
  Future<void> disconnectEngine() async {}
  @override
  void typingEngine(String room, bool active) {}
}

class _NamedFile extends XFile {
  _NamedFile(this.label, int bytes) : super.fromData(Uint8List(bytes));
  final String label;
  @override
  String get name => label;
}

void main() {
  XFile file(String name, int bytes) => _NamedFile(name, bytes);
  Future<Map<String, String>?> upload(_MediaPort p, [XFile? f]) =>
      ChatMediaUpload.uploadFile(
        p,
        'room',
        () => p.current,
        f ?? file('document.pdf', 32),
      );
  test('valid upload uses ticket then binary then commit', () async {
    final p = _MediaPort();
    expect((await upload(p))?['media_id'], 'upload-one');
    expect(p.calls, [
      'room/uploads',
      'binary',
      'room/uploads/upload-one/commit',
    ]);
  });
  test('inactive scope never requests upload ticket', () async {
    final p = _MediaPort()..current = false;
    expect(await upload(p), isNull);
    expect(p.calls, isEmpty);
  });
  test('scope revoked during ticket request never sends binary', () async {
    final p = _MediaPort();
    p.onTicket = () => p.current = false;
    expect(await upload(p), isNull);
    expect(p.calls, ['room/uploads']);
  });
  test('scope revoked during binary transfer never commits', () async {
    final p = _MediaPort();
    p.onUpload = () => p.current = false;
    expect(await upload(p), isNull);
    expect(p.calls, ['room/uploads', 'binary']);
  });
  test(
    'scope revoked during commit never publishes attachment descriptor',
    () async {
      final p = _MediaPort();
      p.onCommit = () => p.current = false;
      expect(await upload(p), isNull);
    },
  );
  test('remote object provider is rejected before binary dispatch', () async {
    final p = _MediaPort()..provider = 'external';
    await expectLater(upload(p), throwsStateError);
    expect(p.calls, ['room/uploads']);
  });
  test('image exceeding four MiB is rejected before ticket', () async {
    final p = _MediaPort();
    await expectLater(upload(p, file('image.png', 4194305)), throwsStateError);
    expect(p.calls, isEmpty);
  });
  test(
    'document exceeding twenty-five MiB is rejected before ticket',
    () async {
      final p = _MediaPort();
      await expectLater(
        upload(p, file('document.pdf', 26214401)),
        throwsStateError,
      );
      expect(p.calls, isEmpty);
    },
  );
  test('invalid encoded image is rejected before ticket', () async {
    final p = _MediaPort();
    await expectLater(upload(p, file('image.png', 10)), throwsStateError);
    expect(p.calls, isEmpty);
  });
}
