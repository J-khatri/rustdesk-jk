import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../models/platform_model.dart';

/// Reseller branding logo.
///
/// The ID server from the dealer setup card (e.g. helplink.in:23116)
/// maps to https://<host>/branding/<id with ':' replaced by '-'>/logo.png
///
/// Behaviour:
/// - The logo follows the CURRENT ID server. When the ID server is changed
///   at runtime, the old dealer's logo is dropped immediately and the new
///   dealer's logo is loaded (no reinstall / restart needed).
/// - Each ID server has its own cache file, so logos never get mixed up.
/// - A cached logo is shown instantly, then refreshed from the server in
///   the background (so a logo changed by the dealer also updates).
/// - Hidden silently when no ID server is set or the server has no logo.
class BrandingLogoWidget extends StatefulWidget {
  const BrandingLogoWidget({super.key});

  @override
  State<BrandingLogoWidget> createState() => _BrandingLogoWidgetState();
}

class _BrandingLogoWidgetState extends State<BrandingLogoWidget> {
  static const _logoHeight = 40.0;
  static const _timeout = Duration(seconds: 6);
  static const _pollInterval = Duration(seconds: 2);

  Uint8List? _logoBytes;
  String _currentServer = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _checkServer();
    // The ID server can be changed from the settings dialog while this page
    // stays alive, so watch it. Reading the option is a cheap local call.
    _poll = Timer.periodic(_pollInterval, (_) => _checkServer());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  String _readServer() {
    try {
      return bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
    } catch (_) {
      return '';
    }
  }

  void _checkServer() {
    final server = _readServer();
    if (server == _currentServer) return;
    _currentServer = server;

    // Server changed: never keep showing the previous dealer's logo.
    if (_logoBytes != null && mounted) {
      setState(() => _logoBytes = null);
    }
    if (server.isNotEmpty) {
      _load(server);
    }
  }

  Future<void> _load(String server) async {
    try {
      var idServer = server;
      if (idServer.startsWith('http://')) {
        idServer = idServer.substring(7);
      } else if (idServer.startsWith('https://')) {
        idServer = idServer.substring(8);
      }
      idServer = idServer.replaceAll('/', '');
      final colon = idServer.indexOf(':');
      final host = colon > 0 ? idServer.substring(0, colon) : idServer;
      final dirName = idServer.replaceAll(':', '-');
      final url = 'https://$host/branding/$dirName/logo.png';

      // One cache file per ID server.
      final safeName = dirName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final dir = await getApplicationSupportDirectory();
      final cacheFile = File('${dir.path}/branding_logo_$safeName.png');

      // 1) Show the cached copy instantly (if any).
      if (await cacheFile.exists() && await cacheFile.length() > 0) {
        final cached = await cacheFile.readAsBytes();
        if (!mounted || server != _currentServer) return;
        setState(() => _logoBytes = cached);
      }

      // 2) Refresh from the server in the background.
      final resp = await http.get(Uri.parse(url)).timeout(_timeout);
      // The user may have switched servers while we were downloading.
      if (!mounted || server != _currentServer) return;

      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        await cacheFile.writeAsBytes(resp.bodyBytes);
        if (!mounted || server != _currentServer) return;
        setState(() => _logoBytes = resp.bodyBytes);
      } else if (resp.statusCode == 404) {
        // This dealer has no logo (anymore): drop stale cache and hide.
        if (await cacheFile.exists()) await cacheFile.delete();
        if (!mounted || server != _currentServer) return;
        setState(() => _logoBytes = null);
      }
    } catch (e) {
      // Offline / timeout: keep whatever (cached) logo is already showing.
      debugPrint('BrandingLogoWidget error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _logoBytes;
    if (bytes == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Image.memory(
        bytes,
        height: _logoHeight,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
