import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'system_channel.dart';

/// The app's idea of the real time.
///
/// * Online: the real time comes from an NTP server (or an HTTPS Date header
///   as a fallback), and the difference from the phone's clock is remembered.
/// * Offline: the remembered difference is used. If the phone has never been
///   online, the phone's own clock is used as is.
/// * If the user changes the phone's clock after a sync, the change is
///   detected through the boot-time counter (elapsedRealtime), which the user
///   cannot change, so the real time stays correct until the next reboot.
///
/// [offset] = phone clock − real time. A phone set 5 minutes fast has an
/// offset of +5 min, and an alarm for a real time T is set at T + offset on
/// the phone's clock.
class TimeService {
  static const _kOffset = 'time_offset_ms';
  static const _kLastSync = 'time_last_sync_ms';
  static const _kAnchorTrue = 'time_anchor_true_ms';
  static const _kAnchorElapsed = 'time_anchor_elapsed_ms';
  static const _kAnchorBoot = 'time_anchor_boot';

  static const _ntpHosts = ['time.google.com', 'time.cloudflare.com', 'pool.ntp.org'];
  static const _tolerance = Duration(seconds: 2);

  static Duration _offset = Duration.zero;
  static DateTime? _lastSync;
  static int? _anchorTrueMs;
  static int? _anchorElapsedMs;
  static int? _anchorBoot;

  static Duration get offset => _offset;
  static DateTime now() => DateTime.now().subtract(_offset);
  static DateTime? get lastSync => _lastSync;
  static bool get everSynced => _lastSync != null;

  static Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    _offset = Duration(milliseconds: p.getInt(_kOffset) ?? 0);
    final ls = p.getInt(_kLastSync);
    _lastSync = ls == null ? null : DateTime.fromMillisecondsSinceEpoch(ls);
    _anchorTrueMs = p.getInt(_kAnchorTrue);
    _anchorElapsedMs = p.getInt(_kAnchorElapsed);
    _anchorBoot = p.getInt(_kAnchorBoot);
    await refresh();
  }

  /// Re-derives the offset from the boot-time anchor, offline. Returns true
  /// if the offset moved (the user changed the phone's clock).
  static Future<bool> refresh() async {
    if (_lastSync == null) return false; // never online: phone clock is the truth
    final elapsed = await SystemChannel.elapsedRealtime();
    if (elapsed == null) return false;
    final boot = await SystemChannel.bootCount();
    final wallMs = DateTime.now().millisecondsSinceEpoch;

    final sameBoot = _anchorTrueMs != null &&
        _anchorElapsedMs != null &&
        elapsed >= _anchorElapsedMs! &&
        (boot == null || _anchorBoot == null || boot == _anchorBoot);

    if (!sameBoot) {
      // New boot and no network yet: assume the phone's clock is off by the
      // same amount as last time, and start tracking from here.
      _anchorTrueMs = wallMs - _offset.inMilliseconds;
      _anchorElapsedMs = elapsed;
      _anchorBoot = boot;
      await _save();
      return false;
    }

    final trueMs = _anchorTrueMs! + (elapsed - _anchorElapsedMs!);
    final newOffset = Duration(milliseconds: wallMs - trueMs);
    final changed = (newOffset - _offset).abs() > _tolerance;
    _offset = newOffset;
    if (changed) await _save();
    return changed;
  }

  /// Asks the internet for the real time. Returns null if offline, otherwise
  /// whether the offset moved by more than two seconds.
  static Future<bool?> sync() async {
    for (final host in _ntpHosts) {
      final s = await _sntp(host);
      if (s != null) return _apply(s);
    }
    final h = await _httpDate();
    if (h != null) return _apply(h);
    return null;
  }

  static Future<bool> _apply(_Sample s) async {
    final elapsed = await SystemChannel.elapsedRealtime();
    final boot = await SystemChannel.bootCount();
    final wall = DateTime.now();
    final trueNow = s.trueTime.add(wall.difference(s.wallAtSample));
    final old = _offset;
    _offset = wall.difference(trueNow);
    _lastSync = trueNow;
    _anchorTrueMs = trueNow.millisecondsSinceEpoch;
    _anchorElapsedMs = elapsed;
    _anchorBoot = boot;
    await _save();
    return (old - _offset).abs() > _tolerance;
  }

  static Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kOffset, _offset.inMilliseconds);
    if (_lastSync != null) {
      await p.setInt(_kLastSync, _lastSync!.millisecondsSinceEpoch);
    }
    if (_anchorTrueMs != null) await p.setInt(_kAnchorTrue, _anchorTrueMs!);
    if (_anchorElapsedMs != null) {
      await p.setInt(_kAnchorElapsed, _anchorElapsedMs!);
    } else {
      await p.remove(_kAnchorElapsed);
    }
    if (_anchorBoot != null) {
      await p.setInt(_kAnchorBoot, _anchorBoot!);
    } else {
      await p.remove(_kAnchorBoot);
    }
  }

  /// Minimal SNTP client (RFC 4330) over UDP port 123.
  static Future<_Sample?> _sntp(String host) async {
    RawDatagramSocket? socket;
    try {
      final addresses =
          await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
      if (addresses.isEmpty) return null;
      final address = addresses.firstWhere(
        (a) => a.type == InternetAddressType.IPv4,
        orElse: () => addresses.first,
      );
      final s = await RawDatagramSocket.bind(
        address.type == InternetAddressType.IPv6
            ? InternetAddress.anyIPv6
            : InternetAddress.anyIPv4,
        0,
      );
      socket = s;
      final completer = Completer<_Sample?>();
      final rtt = Stopwatch()..start();
      s.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final dg = s.receive();
        if (dg == null || dg.data.length < 48) return;
        final data = ByteData.sublistView(dg.data);
        final secs = data.getUint32(40);
        final frac = data.getUint32(44);
        if (secs == 0) return;
        final ms = (secs - 2208988800) * 1000 + ((frac * 1000) >> 32);
        final server = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
        completer.complete(_Sample(server.add(rtt.elapsed ~/ 2), DateTime.now()));
      });
      final packet = Uint8List(48)..[0] = 0x1B; // LI 0, version 3, client mode
      s.send(packet, address, 123);
      return await completer.future
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
    } catch (_) {
      return null;
    } finally {
      socket?.close();
    }
  }

  /// Fallback when UDP is blocked: the Date header of an HTTPS response.
  static Future<_Sample?> _httpDate() async {
    try {
      final rtt = Stopwatch()..start();
      final r = await http
          .head(Uri.parse('https://www.google.com/generate_204'))
          .timeout(const Duration(seconds: 5));
      final d = r.headers['date'];
      if (d == null) return null;
      // Date has whole seconds; +500 ms is the expected truncation.
      final t = HttpDate.parse(d)
          .add(rtt.elapsed ~/ 2 + const Duration(milliseconds: 500));
      return _Sample(t, DateTime.now());
    } catch (_) {
      return null;
    }
  }
}

class _Sample {
  final DateTime trueTime;
  final DateTime wallAtSample;
  const _Sample(this.trueTime, this.wallAtSample);
}
