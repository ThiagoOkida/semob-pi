import 'package:flutter/material.dart';
import '../core/sessao.dart';
import '../data/api.dart';
import 'ui.dart';

class Carregar<T> extends StatefulWidget {
  const Carregar({super.key, required this.carregar, required this.builder});

  final Future<T> Function() carregar;
  final Widget Function(BuildContext context, T dados) builder;

  @override
  State<Carregar<T>> createState() => _CarregarState<T>();
}

class _CarregarState<T> extends State<Carregar<T>> {
  late Future<T> _futuro;
  bool _saindo = false;

  @override
  void initState() {
    super.initState();
    _futuro = widget.carregar();
  }

  void _repetir() => setState(() => _futuro = widget.carregar());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _futuro,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          final e = snap.error;
          if (e is ApiErro && e.sessaoExpirada) {
            if (!_saindo) {
              _saindo = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Sessao.encerrar();
                Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
              });
            }
            return const SizedBox.shrink();
          }
          final msg = e is ApiErro ? e.mensagem : 'Não foi possível carregar os dados.';
          return Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(msg, style: const TextStyle(fontSize: 14.5, height: 1.4)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _repetir,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Tentar de novo'),
                ),
              ],
            ),
          );
        }
        return widget.builder(context, snap.data as T);
      },
    );
  }
}
