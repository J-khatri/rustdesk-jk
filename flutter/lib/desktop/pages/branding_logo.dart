import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../models/platform_model.dart';

/// Reseller branding logo.
///
/// The ID server from the dealer setup card (e.g. helplink.in:23116)
/// maps to https://<host>/branding/<id with ':' replaced by '-'>/logo.png
/// Hidden silently when no ID server is configured or the fetch fails,
/// so a blank-config client looks exactly like a generic app.
class BrandingLogoWidget extends StatefulWidget {
  const BrandingLogoWidget({super.key});

  @override
  State<BrandingLogoWidget> createState() => _BrandingLogoWidgetState();
}

class _BrandingLogoWidgetState extends State<BrandingLogoWidget> {
  static const _logoHeight = 40.0;
  static const _timeout = Duration(seconds: 6);
  String? _logoPath;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    try {
      var idServer =
          bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
      if (idServer.isEmpty) return;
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

      final dir = await getApplicationSupportDirectory();
      final cacheFile = File('${dir.path}/branding_logo.png');
      if (await cacheFile.exists() && await cacheFile.length() > 0) {
        if (mounted) setState(() => _logoPath = cacheFile.path);
        return;
      }
      final resp = await http.get(Uri.parse(url)).timeout(_timeout);
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        await cacheFile.writeAsBytes(resp.bodyBytes);
        if (mounted) setState(() => _logoPath = cacheFile.path);
      }
    } catch (e) {
      debugPrint('BrandingLogoWidget error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = _logoPath;
    if (path == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Image.file(
        File(path),
        height: _logoHeight,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
