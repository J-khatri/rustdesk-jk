import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../models/platform_model.dart';

/// Logo of the dealer that is connecting, shown in the connection (request /
/// chat) window instead of the plain letter avatar.
///
/// The dealer is identified by the ID of the connecting peer. The logo is
/// fetched from the same web host as the ID server:
///   https://<host>/branding/dealers/<dealer id>/logo.png
/// When there is no logo (404, offline, bad image) the [fallback] avatar is
/// shown, so the window always looks right.
class DealerLogoAvatar extends StatefulWidget {
  final String peerId;
  final double size;
  final double borderRadius;
  final Widget fallback;

  const DealerLogoAvatar({
    super.key,
    required this.peerId,
    required this.fallback,
    this.size = 70,
    this.borderRadius = 15,
  });

  @override
  State<DealerLogoAvatar> createState() => _DealerLogoAvatarState();
}

class _DealerLogoAvatarState extends State<DealerLogoAvatar> {
  // Used when the server setting cannot be read in this window.
  static const _defaultHost = 'helplink.in';
  static const _timeout = Duration(seconds: 6);
  static const _maxBytes = 2 * 1024 * 1024;
  // Logos found during this run, so a reconnect shows the logo instantly.
  static final Map<String, Uint8List> _cache = {};

  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = _cache[widget.peerId];
    _load();
  }

  @override
  void didUpdateWidget(covariant DealerLogoAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerId != widget.peerId) {
      _bytes = _cache[widget.peerId];
      _load();
    }
  }

  // Temporary diagnostics: %TEMP%\\helplink_dealer_logo.log
  static void _log(String msg) {
    try {
      File('${Directory.systemTemp.path}/helplink_dealer_logo.log')
          .writeAsStringSync('${DateTime.now().toIso8601String()} $msg\n',
              mode: FileMode.append);
    } catch (_) {}
  }

  String _webHost() {
    try {
      var server =
          bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
      if (server.startsWith('http://')) {
        server = server.substring(7);
      } else if (server.startsWith('https://')) {
        server = server.substring(8);
      }
      server = server.replaceAll('/', '');
      final colon = server.indexOf(':');
      final host = colon > 0 ? server.substring(0, colon) : server;
      return host.isNotEmpty ? host : _defaultHost;
    } catch (e) {
      _log('read server option failed: $e');
      return _defaultHost;
    }
  }

  Future<void> _load() async {
    final id = widget.peerId;
    _log('start peerId="$id"');
    // The id goes into a URL path, so accept plain id characters only.
    if (!RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(id)) {
      _log('peerId rejected');
      return;
    }
    final host = _webHost();
    try {
      final url = 'https://$host/branding/dealers/$id/logo.png';
      _log('GET $url');
      final resp = await http.get(Uri.parse(url)).timeout(_timeout);
      _log('status ${resp.statusCode}, ${resp.bodyBytes.length} bytes, '
          'mounted=$mounted');
      if (!mounted || id != widget.peerId) return;
      if (resp.statusCode == 200 &&
          resp.bodyBytes.isNotEmpty &&
          resp.bodyBytes.length <= _maxBytes) {
        _cache[id] = resp.bodyBytes;
        setState(() => _bytes = resp.bodyBytes);
        _log('logo shown');
      }
    } catch (e) {
      // Offline / timeout / no logo: keep the fallback avatar.
      _log('error: $e');
      debugPrint('DealerLogoAvatar error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) return widget.fallback;
    return Container(
      width: widget.size,
      height: widget.size,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: Image.memory(
        bytes,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => widget.fallback,
      ),
    );
  }
}
