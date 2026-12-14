import 'package:intl/intl.dart';

import '../dados/modelos/debito.dart';
import 'conteudo.dart';

final _reais = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
final _data = DateFormat('dd/MM/yyyy');
final _dataEHora = DateFormat('dd/MM/yyyy HH:mm');

/// Comprovante do débito (ADR 0054 do back-end): cabeçalho com o titular e o imóvel, as faturas com o total e,
/// para cada fatura, o QR Code Pix, o código de barras e a linha digitável. Termina com o aviso de que não vale
/// como quitação. O mesmo conteúdo vira ESC/POS (Bixolon) ou ZPL (Zebra).
List<Bloco> comprovanteDeDebito({
  required DebitoDoImovel debito,
  required String endereco,
  required int numeroDaOs,
  required DateTime impressoEm,
  String? empresa,
}) => [
  Texto(empresa ?? debito.recebedor ?? 'Servico de saneamento', centralizado: true, negrito: true),
  const Texto('Debitos em aberto', centralizado: true),
  const Separador(),
  Texto('Titular: ${debito.nomeTitular}'),
  Texto('Matricula: ${debito.matricula}'),
  if (endereco.isNotEmpty) Texto('Imovel: $endereco'),
  Texto('Posicao de ${_dataEHora.format(debito.posicaoEm.toLocal())}'),
  const Separador(),
  const Colunas('Ref.   Vencimento', 'Valor'),
  for (final f in debito.faturas) Colunas('${f.referenciaCurta} ${_data.format(f.vencimento)}', _reais.format(f.valor)),
  const Separador(),
  Colunas('TOTAL', _reais.format(debito.total), negrito: true),
  const Separador(),
  for (final (i, f) in debito.faturas.indexed) ...[
    const Espaco(),
    Texto('Fatura ${i + 1} de ${debito.faturas.length}: ${f.referenciaCurta}', centralizado: true, negrito: true),
    Texto('Vence em ${_data.format(f.vencimento)} - ${_reais.format(f.valor)}', centralizado: true),
    if (f.pix case final pix?) ...[
      const Texto('Pague com Pix:', centralizado: true),
      Qr(pix),
      const Texto('Pix copia e cola:', centralizado: true),
      Texto(pix, quebrarEmQualquerPonto: true),
    ],
    const Texto('Codigo de barras:', centralizado: true),
    Barras(f.codigoBarras),
    Texto(f.linhaDigitavel, centralizado: true),
    const Separador(),
  ],
  const Texto(
    'Este comprovante NAO vale como quitacao. A baixa do pagamento e feita pela empresa.',
    centralizado: true,
  ),
  Texto('OS $numeroDaOs - ${_dataEHora.format(impressoEm.toLocal())}', centralizado: true),
];
