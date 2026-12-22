import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// One sampler per receiving peer. Never serializes raw stats, SDP or ICE data.
class DecoderDiagnostics {
  DecoderDiagnostics(this._peer, this._textureId, {void Function(String)? log})
    : _log = log ?? debugPrint {
    _timer = Timer.periodic(const Duration(seconds: 5), _sample);
  }

  final RTCPeerConnection _peer;
  final int? _textureId;
  final void Function(String) _log;
  late final Timer _timer;
  bool _reading = false;

  void dispose() => _timer.cancel();

  Future<void> _sample(Timer timer) async {
    if (_reading) return;
    _reading = true;
    try {
      final reports = await _peer.getStats();
      if (!timer.isActive) return;
      final codecs = {
        for (final report in reports)
          if (report.type == 'codec') report.id: report.values['mimeType'],
      };
      var count = 0;
      for (final report in reports) {
        if (report.type != 'inbound-rtp') continue;
        final values = report.values;
        final codec = codecs[values['codecId']];
        final kind = values['kind'] ?? values['mediaType'];
        if (kind != 'video' &&
            !(kind == null && codec is String && codec.startsWith('video/'))) {
          continue;
        }
        final decoded = _number(values['framesDecoded']);
        final seconds = _number(values['totalDecodeTime']);
        final average = decoded != null && decoded > 0 && seconds != null
            ? (seconds * 1000 / decoded).toStringAsFixed(3)
            : null;
        final efficient = values['powerEfficientDecoder'];
        _log(
          '[WebRTC decoder] texture=$_textureId video=${++count} '
          'codec=${_label(codec)} '
          'decoder=${_label(values['decoderImplementation'])} '
          'powerEfficient=${efficient is bool ? efficient : 'unknown'} '
          'size=${_number(values['frameWidth']) ?? '?'}x${_number(values['frameHeight']) ?? '?'} '
          'fps=${_number(values['framesPerSecond']) ?? '?'} '
          'decoded=${decoded ?? '?'} '
          'dropped=${_number(values['framesDropped']) ?? '?'} '
          'meanDecodeMs=${average ?? '?'}',
        );
      }
      if (count == 0) {
        _log('[WebRTC decoder] texture=$_textureId no inbound video stats');
      }
    } catch (_) {
      if (timer.isActive) {
        _log('[WebRTC decoder] texture=$_textureId stats unavailable');
      }
    } finally {
      _reading = false;
    }
  }

  static num? _number(Object? value) =>
      value is num && value.isFinite ? value : null;

  static String _label(Object? value) => value is String && value.isNotEmpty
      ? value.replaceAll(RegExp(r'[\r\n]'), ' ')
      : 'unknown';
}
