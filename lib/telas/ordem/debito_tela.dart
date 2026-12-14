import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/tema.dart';
import '../../dados/modelos/debito.dart';
import '../../jornada/controle_do_dia.dart';
import '../../nucleo/datas.dart';
import '../impressora/impressora_tela.dart';

final _reais = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
final _data = DateFormat('dd/MM/yyyy');

/// Débito do imóvel cortado (ADR 0054): faturas em aberto, total e a impressão do comprovante com Pix e código de
/// barras para o morador pagar. Avisa quando a posição tem mais de 3 dias.
class DebitoTela extends ConsumerStatefulWidget {
  const DebitoTela({super.key, required this.osId});

  final String osId;

  @override
  ConsumerState<DebitoTela> createState() => _DebitoTelaState();
}

class _DebitoTelaState extends ConsumerState<DebitoTela> {
  bool _imprimindo = false;

  Future<void> _imprimir() async {
    setState(() => _imprimindo = true);
    final erro = await ref.read(controleDoDiaProvider.notifier).imprimirDebito(widget.osId);
    if (!mounted) return;
    setState(() => _imprimindo = false);
    final semImpressora = erro == 'Escolha a impressora antes de imprimir.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(erro ?? 'Comprovante impresso.'),
        action: semImpressora
            ? SnackBarAction(
                label: 'Escolher',
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ImpressoraTela())),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final texto = Theme.of(context).textTheme;
    final ordem = ref.watch(
      controleDoDiaProvider.select((d) => d.pacote?.ordens.where((o) => o.id == widget.osId).firstOrNull),
    );
    final DebitoDoImovel? debito = ordem?.debito;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Débito do imóvel'),
        actions: [
          IconButton(
            tooltip: 'Impressora',
            icon: const Icon(Icons.print_rounded),
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ImpressoraTela())),
          ),
        ],
      ),
      body: debito == null
          ? const Center(child: Text('Esta OS não tem débito.'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Text(debito.nomeTitular, style: texto.titleLarge),
                Text('Matrícula ${debito.matricula}', style: TextStyle(color: c.textoSecundario)),
                const SizedBox(height: 12),
                if (debito.desatualizado(DateTime.now()))
                  Card(
                    color: c.perigo.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Posição de ${_data.format(debito.posicaoEm.toLocal())}, com mais de '
                        '${DebitoDoImovel.diasPosicaoAtual} dias: alguma fatura pode já ter sido paga. '
                        'Avise o morador antes de imprimir.',
                      ),
                    ),
                  )
                else
                  Text(
                    'Posição de ${_data.format(debito.posicaoEm.toLocal())} às ${hora(debito.posicaoEm.toLocal())}',
                    style: TextStyle(color: c.textoSecundario),
                  ),
                const SizedBox(height: 12),
                for (final f in debito.faturas)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Referência ${f.referenciaCurta}'),
                    subtitle: Text('Vence em ${_data.format(f.vencimento)}${f.pix == null ? '' : ' · com Pix'}'),
                    trailing: Text(_reais.format(f.valor), style: texto.titleMedium),
                  ),
                const Divider(),
                Row(
                  children: [
                    Expanded(child: Text('Total', style: texto.titleMedium)),
                    Text(_reais.format(debito.total), style: texto.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _imprimindo ? null : _imprimir,
                  icon: const Icon(Icons.print_rounded),
                  label: Text(_imprimindo ? 'Imprimindo…' : 'Imprimir comprovante'),
                ),
                if (debito.impressoEm case final em?) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Impresso às ${hora(em.toLocal())} de ${_data.format(em.toLocal())}.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textoSecundario),
                  ),
                ],
              ],
            ),
    );
  }
}
