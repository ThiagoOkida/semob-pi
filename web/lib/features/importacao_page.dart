import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/sessao.dart';
import '../core/theme.dart';
import '../data/api.dart';
import '../data/repositorio.dart';
import '../shared/app_shell.dart';
import '../shared/salvar.dart';
import '../shared/ui.dart';

class ImportacaoPage extends StatefulWidget {
  const ImportacaoPage({super.key});

  @override
  State<ImportacaoPage> createState() => _ImportacaoPageState();
}

class _ImportacaoPageState extends State<ImportacaoPage> {
  List<ImportacaoApi>? _itens;
  String? _erro;
  bool _enviando = false;
  DateTimeRange? _filtro;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _carregar() async {
    _timer?.cancel();
    try {
      final itens = await Repositorio.importacoes();
      if (!mounted) return;
      setState(() {
        _itens = itens;
        _erro = null;
      });
      if (itens.any((i) => i.situacao == 'Importando')) {
        _timer = Timer(const Duration(seconds: 3), _carregar);
      }
    } on ApiErro catch (e) {
      if (!mounted) return;
      if (e.sessaoExpirada) {
        Sessao.encerrar();
        Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
        return;
      }
      setState(() => _erro = e.mensagem);
    }
  }

  Future<void> _importar() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['html', 'htm'],
      withData: true,
    );
    if (r == null || r.files.isEmpty) return;
    final arq = r.files.first;
    final bytes = arq.bytes;
    if (bytes == null) {
      _aviso('Não foi possível ler o arquivo escolhido.');
      return;
    }
    setState(() => _enviando = true);
    try {
      await Repositorio.enviarRelatorio(arq.name, bytes);
      _aviso('Relatório enviado. Ele aguarda a aprovação do administrador.');
    } on ApiErro catch (e) {
      _aviso(e.mensagem);
    }
    if (mounted) setState(() => _enviando = false);
    await _carregar();
  }

  Future<void> _baixar(ImportacaoApi it) async {
    try {
      final bytes = await Repositorio.baixarRelatorio(it.id);
      final salvou = await salvarArquivo(it.arquivo, Uint8List.fromList(bytes));
      _aviso(salvou ? 'Arquivo baixado.' : 'Download cancelado.');
    } on ApiErro catch (e) {
      _aviso(e.mensagem);
    } catch (e) {
      _aviso('Não foi possível salvar o arquivo: $e');
    }
  }

  Future<void> _decidir(ImportacaoApi it, bool aprovar) async {
    try {
      if (aprovar) {
        await Repositorio.aprovarImportacao(it.id);
        _aviso('Aprovada. Os dados estão sendo gravados; isso pode levar alguns minutos.');
      } else {
        await Repositorio.recusarImportacao(it.id);
        _aviso('Relatório recusado.');
      }
    } on ApiErro catch (e) {
      _aviso(e.mensagem);
    }
    await _carregar();
  }

  String _kind(String s) => switch (s) {
        'Aprovada' => 'ok',
        'Rejeitada' || 'Erro' => 'bad',
        _ => 'warn',
      };

  Widget _acao(ImportacaoApi it) {
    switch (it.situacao) {
      case 'Pendente':
        if (!Sessao.ehAdmin) return cellText('Aguardando o administrador', color: AppColors.muted, size: 12.5);
        return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          IconButton(
            tooltip: 'Baixar arquivo para conferir',
            visualDensity: VisualDensity.compact,
            onPressed: () => _baixar(it),
            icon: const Icon(Icons.download_outlined, size: 20),
          ),
          TextButton(onPressed: () => _decidir(it, true), child: const Text('Aprovar')),
          TextButton(
            onPressed: () => _decidir(it, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.bad),
            child: const Text('Recusar'),
          ),
        ]);
      case 'Importando':
        return cellText('Gravando dados...', color: AppColors.muted, size: 12.5);
      case 'Erro':
        return Tooltip(
          message: it.erro ?? 'Falha ao gravar',
          child: cellText('Falhou. Envie de novo.', color: AppColors.bad, size: 12.5),
        );
      default:
        return cellText(it.por ?? '', color: AppColors.muted, size: 12.5);
    }
  }

  static String _dataHora(DateTime? d) =>
      d == null ? '—' : '${fmtDate(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  List<ImportacaoApi> _filtrados(List<ImportacaoApi> itens) {
    final f = _filtro;
    if (f == null) return itens;
    final ini = DateTime(f.start.year, f.start.month, f.start.day);
    final fim = DateTime(f.end.year, f.end.month, f.end.day).add(const Duration(days: 1));
    return [
      for (final it in itens)
        if (it.enviadoEm != null && !it.enviadoEm!.isBefore(ini) && it.enviadoEm!.isBefore(fim)) it,
    ];
  }

  Future<void> _escolherPeriodo() async {
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final primeiro = DateTime(2026, 1, 1);
    final atual = _filtro;

    final ini = await showDatePicker(
      context: context,
      initialDate: atual?.start ?? hoje,
      firstDate: primeiro,
      lastDate: hoje,
      helpText: 'Enviados a partir de',
      confirmText: 'Próximo',
      cancelText: 'Cancelar',
    );
    if (ini == null || !mounted) return;

    final sugestao = (atual != null && !atual.end.isBefore(ini)) ? atual.end : ini;
    final fim = await showDatePicker(
      context: context,
      initialDate: sugestao,
      firstDate: ini,
      lastDate: hoje,
      helpText: 'Enviados até',
      confirmText: 'Aplicar',
      cancelText: 'Cancelar',
    );
    if (fim == null || !mounted) return;
    setState(() => _filtro = DateTimeRange(start: ini, end: fim));
  }

  Widget _barraFiltro(int mostrados, int total) {
    final f = _filtro;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: _escolherPeriodo,
            icon: const Icon(Icons.date_range, size: 18),
            label: Text(f == null ? 'Filtrar por data de envio' : '${fmtDate(f.start)} a ${fmtDate(f.end)}'),
          ),
          if (f != null) ...[
            TextButton.icon(
              onPressed: () => setState(() => _filtro = null),
              icon: const Icon(Icons.close, size: 16),
              label: const Text('Limpar'),
            ),
            cellText('$mostrados de $total relatórios', color: AppColors.muted, size: 12.5),
          ],
        ],
      ),
    );
  }

  Widget _cartoes(List<ImportacaoApi> itens) {
    return Column(
      children: [
        for (final it in itens)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: cellText(it.arquivo, bold: true, size: 14)),
                  const SizedBox(width: 8),
                  Tag(it.situacao, kind: _kind(it.situacao)),
                ]),
                const SizedBox(height: 6),
                cellText('${it.tipo}${it.periodo.isEmpty ? '' : ' · ${it.periodo}'}', color: AppColors.muted, size: 12.5),
                const SizedBox(height: 2),
                cellText('${it.registros} registros · enviado por ${it.enviadoPor} em ${_dataHora(it.enviadoEm)}', color: AppColors.muted, size: 12.5),
                const SizedBox(height: 8),
                _acao(it),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final itens = _itens;
    final pend = itens?.where((i) => i.situacao == 'Pendente').length ?? 0;
    return AppShell(
      route: '/importacoes',
      dataSelecionavel: false,
      title: 'Importações',
      actions: [
        FilledButton.icon(
          onPressed: _enviando ? null : _importar,
          icon: const Icon(Icons.upload_file, size: 18),
          label: Text(_enviando ? 'Enviando...' : 'Importar relatório'),
        ),
      ],
      child: _erro != null
          ? Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_erro!),
                const SizedBox(height: 12),
                OutlinedButton.icon(onPressed: _carregar, icon: const Icon(Icons.refresh, size: 18), label: const Text('Tentar de novo')),
              ]),
            )
          : itens == null
              ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
              : SectionBox(
                  title: 'Relatórios importados',
                  subtitle: '$pend aguardando aprovação · arquivos HTML do Smart Report',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _barraFiltro(_filtrados(itens).length, itens.length),
                      if (_filtrados(itens).isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: cellText('Nenhum relatório enviado nesse período.', color: AppColors.muted),
                        )
                      else
                  LayoutBuilder(
                    builder: (context, c) => c.maxWidth < 760 ? _cartoes(_filtrados(itens)) : DataTbl(
                    minWidth: 1250,
                    headers: const ['Arquivo', 'Tipo', 'Período', 'Registros', 'Enviado por', 'Enviado em', 'Situação', 'Ação'],
                    flex: const [5, 3, 3, 2, 3, 3, 2, 4],
                    alignRight: const {3},
                    rows: [
                      for (final it in _filtrados(itens))
                        [
                          cellText(it.arquivo, bold: true, size: 13),
                          cellText(it.tipo),
                          cellText(it.periodo.isEmpty ? '—' : it.periodo),
                          cellText(it.registros),
                          Padding(
                            padding: const EdgeInsets.only(left: 28),
                            child: cellText(it.enviadoPor, color: AppColors.muted, size: 12.5),
                          ),
                          cellText(_dataHora(it.enviadoEm), color: AppColors.muted, size: 12.5),
                          Tag(it.situacao, kind: _kind(it.situacao)),
                          _acao(it),
                        ],
                    ],
                  ),
                  ),
                    ],
                  ),
                ),
    );
  }
}
