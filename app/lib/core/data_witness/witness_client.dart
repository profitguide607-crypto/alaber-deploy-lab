import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import 'witness_codec.dart';
import 'witness_key_ring.dart';
import 'witness_local_audit.dart';
import 'witness_store.dart';

// INACTIVE. Inject the EXISTING witness transport, never constructs HTTP/API.
// Guards must bind immutable session/user/company/workspace/endpoint+restore
// context. No default-allow guards, automatic enrollment or test fallback.
class DurableWitnessClient {
  DurableWitnessClient({
    required this.store,
    required this.keys,
    required this.scope,
    required this.device,
    required this.epoch,
    required List<int> serverPublic,
    required this.serverKeyId,
    required this.send,
    required this.guard,
  }) : serverPublic = List.unmodifiable(serverPublic);
  final WitnessDurableStore store;
  final WitnessKeyRing keys;
  final String scope, device, epoch, serverKeyId;
  final List<int> serverPublic;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>) send;
  final void Function() guard;
  bool _busy = false;
  Future<T> _exclusive<T>(Future<T> Function() work) async {
    guard();
    if (_busy) witnessFail();
    _busy = true;
    try {
      return await work();
    } finally {
      _busy = false;
    }
  }

  Future<Map<String, dynamic>> _request(
    String protocol,
    Map<String, dynamic> body,
  ) async {
    guard();
    if (keys.scope != scope) witnessFail();
    final public = await keys.signing.extractPublicKey();
    guard();
    if (witnessB64(public.bytes) != device) witnessFail();
    final f = {
      'protocol': protocol,
      'scope': scope,
      'device': device,
      'nonce': witnessRandom(),
      'issued_at': DateTime.now().millisecondsSinceEpoch,
      'body': body,
    };
    final signature = await Ed25519().sign(
      utf8.encode(witnessCanonical(f)),
      keyPair: keys.signing,
    );
    guard();
    final raw = await send({...f, 'signature': witnessB64(signature.bytes)});
    guard();
    final r = await witnessVerify(raw, serverPublic);
    guard();
    final now = DateTime.now().millisecondsSinceEpoch, expiry = r['expires_at'];
    if (r['protocol'] != 'data-witness-response-v1' ||
        r['request'] != f['nonce'] ||
        r['scope'] != scope ||
        r['device'] != device ||
        r['epoch'] != epoch ||
        r['key_id'] != serverKeyId ||
        expiry is! int ||
        expiry < now ||
        expiry > now + 35000 ||
        r['sequence'] is! int ||
        (r['sequence'] as int) < 0) {
      witnessFail();
    }
    return {...r, 'signature': raw['signature']};
  }

  Future<Map<String, dynamic>?> _load() async {
    guard();
    final raw = await store.read();
    guard();
    if (raw == null) return null;
    final b = witnessCopy(raw), mac = b.remove('audit');
    if (b.length != 8 ||
        b['format'] != 'data-witness-client-v1' ||
        b['scope'] != scope ||
        b['device'] != device ||
        b['epoch'] != epoch ||
        !witnessEqual(witnessMac(keys.audit, b), mac)) {
      witnessFail();
    }
    validateWitnessAudit(b['events']);
    return raw;
  }

  Future<void> _write(
    Map<String, dynamic>? old,
    dynamic local,
    dynamic pending, {
    String? retired,
  }) async {
    final operation = pending != null
        ? pending['intent']['operation']
        : old?['pending']['intent']['operation'];
    if (operation is! String) witnessFail();
    final events = appendWitnessAudit(
      old?['events'],
      pending != null
          ? 'stage'
          : retired != null
          ? 'retire'
          : 'finalize',
      operation,
    );
    final body = {
      'format': 'data-witness-client-v1',
      'events': events,
      'scope': scope,
      'device': device,
      'epoch': epoch,
      'local': local,
      'pending': pending,
      'retired': retired ?? old?['retired'],
    };
    final next = {...body, 'audit': witnessMac(keys.audit, body)};
    // Audit self-check before publishing the single local atomic envelope.
    if (!witnessEqual(witnessMac(keys.audit, body), next['audit'])) {
      witnessFail();
    }
    guard();
    await store.compareAndSwap(witnessDigest(old), next);
    guard();
  }

  Future<Map<String, dynamic>> prepare(Map<String, dynamic> record) =>
      _exclusive(() async {
        final input = witnessCopy(record), serialized = witnessCanonical(input);
        if (input.length != 2 ||
            input['kind'] != 'data' ||
            input['payload'] is! Map<String, dynamic> ||
            utf8.encode(serialized).length > 16384 ||
            RegExp(r'"(?:media|attachment|file|bytes)"\s*:')
                .hasMatch(serialized)) {
          witnessFail();
        }
        final old = await _load();
        if (old?['pending'] != null) witnessFail();
        final base = await _request('data-witness-read-v1', {}),
            local = old?['local'];
        if (base['status'] != 'head' ||
            (local == null
                ? base['sequence'] != 0
                : local['sequence'] != base['sequence'] ||
                      local['head'] != base['head'])) {
          witnessFail();
        }
        final operation = witnessRandom(),
            aad = {
              'scope': scope,
              'device': device,
              'operation': operation,
              'previous': base['head'],
            };
        final box = await AesGcm.with256bits().encrypt(
          utf8.encode(serialized),
          secretKey: SecretKey(keys.data),
          aad: utf8.encode(witnessCanonical(aad)),
        );
        guard();
        final object = {
          'aad': aad,
          'iv': witnessB64(box.nonce),
          'tag': witnessB64(box.mac.bytes),
          'data': witnessB64(box.cipherText),
        };
        final intent = {
          'scope': scope,
          'device': device,
          'operation': operation,
          'expected_sequence': base['sequence'],
          'expected_head': base['head'],
          'next_head': witnessDigest(object),
        };
        final review = {
          'object': object,
          'intent': intent,
          'command': witnessDigest(intent),
          'base': base,
          'approved': false,
          'expires_at': DateTime.now().millisecondsSinceEpoch + 30000,
          'local_digest': witnessDigest(old),
        };
        return {
          ...review,
          'review_proof': witnessMac(keys.audit, {
            'domain': 'review',
            'body': review,
          }),
        };
      });
  Future<void> save(
    Map<String, dynamic> prepared, {
    required bool approved,
  }) => _exclusive(() async {
    final copy = witnessCopy(prepared), proof = copy.remove('review_proof');
    if (!approved ||
        !witnessEqual(
          witnessMac(keys.audit, {'domain': 'review', 'body': copy}),
          proof,
        ) ||
        copy['approved'] != false ||
        copy['expires_at'] is! int ||
        (copy['expires_at'] as int) < DateTime.now().millisecondsSinceEpoch) {
      witnessFail();
    }
    final old = await _load(), intent = copy['intent'] as Map<String, dynamic>;
    if (old?['pending'] != null ||
        witnessDigest(old) != copy['local_digest'] ||
        witnessDigest(copy['object']) != intent['next_head'] ||
        witnessDigest(intent) != copy['command']) {
      witnessFail();
    }
    final pending = {...copy, 'approved': true};
    await _write(old, old?['local'], pending);
    // Durable stage is committed BEFORE any remote commitment. Failure/unknown
    // outcome keeps pending; recovery queries STATUS, never replays COMMIT.
    final response = await _request('data-witness-commit-v1', {
      'operation': intent['operation'],
      'expected_sequence': intent['expected_sequence'],
      'expected_head': intent['expected_head'],
      'next_head': intent['next_head'],
      'base': copy['base'],
    });
    await _finish(response);
  });
  Future<void> _finish(Map<String, dynamic> response) async {
    final old = await _load(), p = old?['pending'];
    if (p is! Map<String, dynamic> || response['status'] != 'committed') {
      witnessFail();
    }
    final i = p['intent'],
        c = await witnessVerify(
          Map<String, dynamic>.from(response['commit'] as Map),
          serverPublic,
        );
    guard();
    if (c.length != 10 ||
        c['protocol'] != 'data-witness-commit-receipt-v1' ||
        c['scope'] != scope ||
        c['device'] != device ||
        c['epoch'] != epoch ||
        c['key_id'] != serverKeyId ||
        c['command'] != p['command'] ||
        c['operation'] != i['operation'] ||
        c['previous'] != i['expected_head'] ||
        c['sequence'] != (i['expected_sequence'] as int) + 1 ||
        c['head'] != i['next_head'] ||
        response['sequence'] != c['sequence'] ||
        response['head'] != c['head'] ||
        response['command'] != c['command'] ||
        response['operation'] != c['operation'] ||
        witnessDigest(p['object']) != c['head']) {
      witnessFail();
    }
    await _write(old, {
      'object': p['object'],
      'sequence': c['sequence'],
      'head': c['head'],
      'receipt': response['commit'],
    }, null);
  }

  Future<String> recover() => _exclusive(() async {
    final old = await _load(), p = old?['pending'];
    if (p == null) return 'no_pending';
    final response = await _request('data-witness-status-v1', {
      'operation': p['intent']['operation'],
      'command': p['command'],
    });
    if (response['operation'] != p['intent']['operation'] ||
        response['command'] != p['command']) {
      witnessFail();
    }
    if (response['status'] == 'not_found') {
      return 'fresh_owner_approval_required';
    }
    await _finish(response);
    return 'recovered';
  });

  /// Explicit abandon of a proven uncommitted intent, never data deletion.
  /// Requires a fresh signed STATUS and fresh owner decision; no COMMIT retry.
  Future<void> abandonUncommitted({required bool ownerApproved}) =>
      _exclusive(() async {
        if (!ownerApproved) witnessFail();
        final old = await _load(), p = old?['pending'];
        if (p == null) witnessFail();
        final response = await _request('data-witness-status-v1', {
          'operation': p['intent']['operation'],
          'command': p['command'],
        });
        if (response['operation'] != p['intent']['operation'] ||
            response['command'] != p['command'] ||
            response['status'] != 'not_found' ||
            // Server v1 response lifetime is EXACTLY 30s. Its signed issuance
            // time must exceed original base expiry: a delayed COMMIT can no
            // longer succeed. Fresh STATUS alone is not a cancellation fence.
            (response['expires_at'] as int) - 30000 <=
                (p['base']['expires_at'] as int) ||
            response['sequence'] != p['intent']['expected_sequence'] ||
            response['head'] != p['intent']['expected_head']) {
          witnessFail();
        }
        await _write(
          old,
          old?['local'],
          null,
          retired: p['intent']['operation'] as String,
        );
      });
  Future<Map<String, dynamic>> read() => _exclusive(() async {
    final old = await _load(), local = old?['local'];
    if (local == null || old?['pending'] != null) witnessFail();
    final receipt = await witnessVerify(
      Map<String, dynamic>.from(local['receipt'] as Map),
      serverPublic,
    );
    guard();
    final head = await _request('data-witness-read-v1', {}),
        object = Map<String, dynamic>.from(local['object'] as Map);
    if (head['status'] != 'head' ||
        receipt['protocol'] != 'data-witness-commit-receipt-v1' ||
        receipt['key_id'] != serverKeyId ||
        receipt['scope'] != scope ||
        receipt['device'] != device ||
        receipt['epoch'] != epoch ||
        receipt['sequence'] != local['sequence'] ||
        receipt['head'] != local['head'] ||
        head['sequence'] != local['sequence'] ||
        head['head'] != local['head'] ||
        witnessDigest(object) != local['head']) {
      witnessFail();
    }
    final aad = object['aad'];
    if (aad['scope'] != scope ||
        aad['device'] != device ||
        aad['operation'] != receipt['operation'] ||
        aad['previous'] != receipt['previous']) {
      witnessFail();
    }
    final bytes = await AesGcm.with256bits().decrypt(
      SecretBox(
        witnessDecode(object['data'] as String),
        nonce: witnessDecode(object['iv'] as String),
        mac: Mac(witnessDecode(object['tag'] as String)),
      ),
      secretKey: SecretKey(keys.data),
      aad: utf8.encode(witnessCanonical(aad)),
    );
    guard();
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  });
}
