import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/dependencias.dart';
import '../../impressao/conteudo.dart';
import '../../impressao/escpos.dart';
import '../../impressao/impressora.dart';
import '../../impressao/zpl.dart';

/// Escolha da impressora térmica (ADR 0054): uma das pareadas no Bluetooth do celular, a linguagem (Zebra em ZPL,
/// Bixolon em ESC/POS) e a largura do papel; a página de teste confere tudo antes de ir a campo.
class ImpressoraTela extends ConsumerStatefulWidget {
  const ImpressoraTela({super.key});

  @override
  ConsumerState<ImpressoraTela> createState() => _ImpressoraTelaState();
}

class _ImpressoraTelaState extends ConsumerState<ImpressoraTela> {
  List<({String endereco, String nome})>? _pareadas;
  ImpressoraEscolhida? _escolhida;
  String? _erro;
  bool _imprimindo = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final escolhida = await ref.read(armazemProvider).lerImpressora();
    if (mounted) setState(() => _escolhida = escolhida);
    await _buscar();
  }

  Future<void> _buscar() async {
    setState(() => _erro = null);
    try {
      final pareadas = await ref.read(impressorasProvider).pareadas();
      if (mounted) setState(() => _pareadas = pareadas);
    } on FalhaNaImpressao catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    }
  }

  Future<void> _guardar(ImpressoraEscolhida impressora) async {
    await ref.read(armazemProvider).guardarImpressora(impressora);
    if (mounted) setState(() => _escolhida = impressora);
  }

  Future<void> _testar() async {
    final i = _escolhida;
    if (i == null) return;
    setState(() => _imprimindo = true);
    final blocos = paginaDeTeste(i);
    final bytes = i.linguagem == Linguagem.zpl ? paraZpl(blocos, i.papel) : paraEscpos(blocos, i.papel);
    String mensagem;
    try {
      await ref.read(impressorasProvider).imprimir(i.endereco, bytes);
      mensagem = 'Página de teste enviada. Confira se o QR Code e o código de barras saíram inteiros.';
    } on FalhaNaImpressao catch (e) {
      mensagem = e.mensagem;
    }
    if (!mounted) return;
    setState(() => _imprimindo = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensagem)));
  }

  @override
  Widget build(BuildContext context) {
    final escolhida = _escolhida;
    final pareadas = _pareadas;
    return Scaffold(
      appBar: AppBar(title: const Text('Impressora')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const Text(
            'Pareie a impressora nas configurações de Bluetooth do celular e escolha-a aqui. '
            'Zebra (ZQ520, ZQ521 e outras) usa ZPL; Bixolon usa ESC/POS.',
          ),
          const SizedBox(height: 16),
          if (_erro case final erro?) ...[
            Text(erro, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _buscar,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar de novo'),
            ),
          ] else if (pareadas == null)
            const Center(child: CircularProgressIndicator())
          else if (pareadas.isEmpty)
            const Text('Nenhum aparelho pareado no Bluetooth do celular.')
          else
            RadioGroup<String>(
              groupValue: escolhida?.endereco,
              onChanged: (endereco) {
                final p = pareadas.firstWhere((p) => p.endereco == endereco);
                final palpite = palpiteDaImpressora(p.nome);
                _guardar(
                  ImpressoraEscolhida(
                    endereco: p.endereco,
                    nome: p.nome,
                    linguagem: palpite.linguagem,
                    papel: palpite.papel,
                  ),
                );
              },
              child: Column(
                children: [
                  for (final p in pareadas)
                    RadioListTile<String>(value: p.endereco, title: Text(p.nome), subtitle: Text(p.endereco)),
                ],
              ),
            ),
          if (escolhida != null) ...[
            const Divider(height: 32),
            Text('Linguagem', style: Theme.of(context).textTheme.titleSmall),
            SegmentedButton<Linguagem>(
              segments: [for (final l in Linguagem.values) ButtonSegment(value: l, label: Text(l.rotulo))],
              selected: {escolhida.linguagem},
              onSelectionChanged: (s) => _guardar(
                ImpressoraEscolhida(
                  endereco: escolhida.endereco,
                  nome: escolhida.nome,
                  linguagem: s.single,
                  papel: escolhida.papel,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Largura do papel', style: Theme.of(context).textTheme.titleSmall),
            SegmentedButton<Papel>(
              segments: [for (final p in Papel.values) ButtonSegment(value: p, label: Text(p.rotulo))],
              selected: {escolhida.papel},
              onSelectionChanged: (s) => _guardar(
                ImpressoraEscolhida(
                  endereco: escolhida.endereco,
                  nome: escolhida.nome,
                  linguagem: escolhida.linguagem,
                  papel: s.single,
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _imprimindo ? null : _testar,
              icon: const Icon(Icons.print_rounded),
              label: Text(_imprimindo ? 'Imprimindo…' : 'Imprimir página de teste'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Texto, QR Code e código de barras de exemplo, para conferir largura e leitura.
List<Bloco> paginaDeTeste(ImpressoraEscolhida i) => [
  const Texto('Pagina de teste', centralizado: true, negrito: true),
  Texto('${i.nome} - ${i.linguagem.rotulo} - ${i.papel.rotulo}', centralizado: true),
  const Separador(),
  const Colunas('Total', r'R$ 123,45', negrito: true),
  const Qr('Aurora - teste de impressao'),
  const Barras('82680000001234500012026110000000001234567000'),
  const Texto('82680000001-8 23450001202-1 61100000000-4 01234567000-9', centralizado: true),
  const Separador(),
];
