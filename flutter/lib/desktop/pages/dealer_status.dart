import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';

import 'dealer_licence.dart';
import 'dealer_logo.dart';

enum _DealerNet { checking, ok, down }

/// HelpLink: status line of the dealer (outgoing-only) app.
///
/// The dealer app never registers with the server, so it has no "Ready" status
/// of its own. This line shows whether the HelpLink network can be reached
/// (a WebSocket handshake on port 443 with the ID server) and whether a
/// licence key has been entered.
class DealerStatusBar extends StatefulWidget {
  const DealerStatusBar({Key? key}) : super(key: key);

  @override
  State<DealerStatusBar> createState() => _DealerStatusBarState();
}

class _DealerStatusBarState extends State<DealerStatusBar> {
  _DealerNet _net = _DealerNet.checking;
  Timer? _timer;
  bool _busy = false;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _check();
    // Every 3 s the line is redrawn (licence key changes show up quickly),
    // every 12 s the network is tested again.
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      setState(() {});
      _ticks++;
      if (_ticks % 4 == 0) _check();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_busy) return;
    _busy = true;
    var next = _DealerNet.down;
    try {
      final ws = await WebSocket.connect('wss://${DealerLogo.webHost()}/ws/id')
          .timeout(const Duration(seconds: 8));
      next = _DealerNet.ok;
      await ws.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    _busy = false;
    if (mounted) setState(() => _net = next);
  }

  @override
  Widget build(BuildContext context) {
    Color color;
    String text;
    if (!dealerLicenceKeySet()) {
      color = kColorWarn;
      text = 'Enter your dealer licence key in Settings > Network';
    } else if (_net == _DealerNet.checking) {
      color = kColorWarn;
      text = 'Connecting to HelpLink network...';
    } else if (_net == _DealerNet.ok) {
      color = const Color.fromARGB(255, 50, 190, 166);
      text = 'Connected to HelpLink network';
    } else {
      color = const Color.fromARGB(255, 224, 79, 95);
      text = 'Cannot reach HelpLink network. Check your internet connection.';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            height: 8,
            width: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}
