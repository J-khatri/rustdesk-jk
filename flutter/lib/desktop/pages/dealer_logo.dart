import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../models/platform_model.dart';

/// Logo of the dealer that is connecting, shown in the connection (request /
/// chat) window.
///
/// The dealer is identified by the ID of the connecting peer. The logo is
/// fetched from the same web host as the ID server:
///   https://<host>/branding/dealers/<dealer id>/logo.png
/// When there is no logo (404, offline, bad image) nothing is shown and the
/// normal avatar stays, so the window always looks right.
class DealerLogo {
  // Used when the server setting cannot be read in this window.
  static const _defaultHost = 'helplink.in';
  static const _timeout = Duration(seconds: 6);
  static const _maxBytes = 2 * 1024 * 1024;

  // Logos found during this run, so a reconnect shows the logo instantly.
  static final Map<String, Uint8List> _cache = {};
  static final Set<String> _loading = {};
  // Bumped whenever a logo arrives, so listening widgets rebuild.
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);

  static Uint8List? get(String peerId) => _cache[peerId];

  // One-line message of the dealer (banner.txt), shown as a scrolling strip.
  static const _maxTextBytes = 1024;
  static const _maxTextChars = 120;
  static final Map<String, String> _texts = {};
  static final Set<String> _loadingText = {};

  static String? text(String peerId) => _texts[peerId];

  /// Plain text only: control characters removed, spaces collapsed, length capped.
  static String cleanText(String raw) {
    var t = raw.replaceAll(RegExp(r'[\u0000-\u001F\u007F]+'), ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length > _maxTextChars) t = t.substring(0, _maxTextChars).trim();
    return t;
  }

  static Future<void> ensureText(String id) async {
    if (_texts.containsKey(id) || _loadingText.contains(id)) return;
    if (!RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(id)) return;
    _loadingText.add(id);
    try {
      final url = 'https://${_webHost()}/branding/dealers/$id/banner.txt';
      final resp = await http.get(Uri.parse(url)).timeout(_timeout);
      if (resp.statusCode == 200 &&
          resp.bodyBytes.isNotEmpty &&
          resp.bodyBytes.length <= _maxTextBytes) {
        final t = cleanText(utf8.decode(resp.bodyBytes, allowMalformed: true));
        if (t.isNotEmpty) {
          _texts[id] = t;
          changed.value++;
        }
      }
    } catch (e) {
      debugPrint('DealerLogo text error: $e');
    } finally {
      _loadingText.remove(id);
    }
  }

  static String _webHost() {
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
    } catch (_) {
      return _defaultHost;
    }
  }

  static Future<void> ensure(String id) async {
    if (_cache.containsKey(id) || _loading.contains(id)) return;
    // The id goes into a URL path, so accept plain id characters only.
    if (!RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(id)) return;
    _loading.add(id);
    try {
      final url = 'https://${_webHost()}/branding/dealers/$id/logo.png';
      final resp = await http.get(Uri.parse(url)).timeout(_timeout);
      if (resp.statusCode == 200 &&
          resp.bodyBytes.isNotEmpty &&
          resp.bodyBytes.length <= _maxBytes) {
        _cache[id] = resp.bodyBytes;
        changed.value++;
      }
    } catch (e) {
      // Offline / timeout / no logo: keep the normal avatar.
      debugPrint('DealerLogo error: $e');
    } finally {
      _loading.remove(id);
    }
  }
}

/// Wide logo strip shown at the top of the request window. Empty when the
/// dealer has no logo.
class DealerLogoBanner extends StatefulWidget {
  final String peerId;
  final double height;

  const DealerLogoBanner({super.key, required this.peerId, this.height = 90});

  @override
  State<DealerLogoBanner> createState() => _DealerLogoBannerState();
}

class _DealerLogoBannerState extends State<DealerLogoBanner> {
  @override
  void initState() {
    super.initState();
    DealerLogo.ensure(widget.peerId);
  }

  @override
  void didUpdateWidget(covariant DealerLogoBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerId != widget.peerId) DealerLogo.ensure(widget.peerId);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: DealerLogo.changed,
      builder: (context, _, __) {
        final bytes = DealerLogo.get(widget.peerId);
        if (bytes == null) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          height: widget.height,
          margin: const EdgeInsets.only(bottom: 10, right: 5),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

/// Slow scrolling one-line message from the dealer, under the logo.
/// Plain text only (no links, no buttons) and always labelled as coming from
/// the dealer, so it cannot pass as a message of the system.
class DealerMessageStrip extends StatefulWidget {
  final String peerId;

  const DealerMessageStrip({super.key, required this.peerId});

  @override
  State<DealerMessageStrip> createState() => _DealerMessageStripState();
}

class _DealerMessageStripState extends State<DealerMessageStrip>
    with SingleTickerProviderStateMixin {
  static const _label = 'Message from dealer: ';
  static const _speed = 30.0; // pixels per second, slow on purpose
  static const _style = TextStyle(color: Colors.white, fontSize: 13);
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(seconds: 10));
    DealerLogo.ensureText(widget.peerId);
  }

  @override
  void didUpdateWidget(covariant DealerMessageStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.peerId != widget.peerId) DealerLogo.ensureText(widget.peerId);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  double _textWidth(String t) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: _style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: DealerLogo.changed,
      builder: (context, _, __) {
        final text = DealerLogo.text(widget.peerId);
        if (text == null || text.isEmpty) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          height: 28,
          margin: const EdgeInsets.only(bottom: 10, right: 5),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.18),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Text(_label,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold)),
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  final avail = box.maxWidth;
                  final w = _textWidth(text);
                  if (w <= avail) {
                    _ctl.stop();
                    return Align(
                        alignment: Alignment.centerLeft,
                        child: Text(text, style: _style, maxLines: 1));
                  }
                  final total = avail + w;
                  _ctl.duration =
                      Duration(milliseconds: (total / _speed * 1000).round());
                  if (!_ctl.isAnimating) _ctl.repeat();
                  return ClipRect(
                    child: AnimatedBuilder(
                      animation: _ctl,
                      builder: (context, _) => OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: 0,
                        maxWidth: double.infinity,
                        child: Transform.translate(
                          offset: Offset(avail - _ctl.value * total, 0),
                          child: Text(text,
                              style: _style, maxLines: 1, softWrap: false),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        );
      },
    );
  }
}
