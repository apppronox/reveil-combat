import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'calendar.dart';
import 'look.dart';
import 'store.dart';

/// Écran sombre à laisser allumé sur la table de nuit.
class NightPage extends StatefulWidget {
  const NightPage(this.store, this.event, {super.key});
  final Store store;
  final Event event;

  @override
  State<NightPage> createState() => _NightPageState();
}

class _NightPageState extends State<NightPage> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    channel.invokeMethod<void>('nightMode', {'on': true});
    _tick = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    channel.invokeMethod<void>('nightMode', {'on': false});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final s = widget.store, e = widget.event, t = now();
            final order = e.fights.where((f) => f.section != 'announced').toList();
            final left = order.where((f) => !s.isDone(e, f)).toList();
            final current = s.currentFight(e);
            final next = left.where((f) => f.id != current?.id).firstOrNull;
            final alert = left.where((f) => s.modeOf(f) != AlertMode.none).firstOrNull;
            final at = alert == null ? null : s.alertTime(e, alert);
            String when(Fight f) {
              final x = s.estimate(e, f);
              return x == null ? '' : 'vers ${frTime(x)}';
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const SizedBox(height: 24),
                        Text('${t.hour}:${t.minute.toString().padLeft(2, '0')}',
                            style: poster(104, color: bell)),
                        const SizedBox(height: 32),
                        if (current != null) _line('En ce moment', current.names, ''),
                        if (next != null)
                          _line(current == null ? 'Premier combat' : 'Ensuite', next.names, when(next)),
                        if (left.isEmpty) _line('Soirée terminée', 'Bonne nuit', ''),
                        if (alert != null)
                          _line(
                              s.modeOf(alert) == AlertMode.alarm ? 'Ton réveil' : 'Ta notification',
                              alert.names,
                              at == null ? when(alert) : 'vers ${frTime(at)}')
                        else if (left.isNotEmpty)
                          const Text('Aucune alerte choisie pour la suite.',
                              style: TextStyle(color: dim, fontSize: 17)),
                      ]),
                    ),
                  ),
                  const Text('Laisse le téléphone branché.',
                      style: TextStyle(color: dim, fontSize: 14)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: dim,
                        side: const BorderSide(color: mat, width: 2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Quitter le mode nuit'),
                  ),
                ]),
              ),
            );
          },
        ),
      );

  Widget _line(String label, String names, String time) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(time.isEmpty ? label : '$label, $time',
              style: const TextStyle(color: dim, fontSize: 16)),
          const SizedBox(height: 2),
          Text(names, style: poster(27)),
        ]),
      );
}
