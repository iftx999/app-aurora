/// Débito do imóvel cortado, vindo no pacote do dia (ADR 0054 do back-end). Fica só no banco cifrado do celular.
class DebitoDoImovel {
  const DebitoDoImovel({
    required this.matricula,
    required this.nomeTitular,
    required this.total,
    required this.posicaoEm,
    required this.faturas,
    this.recebedor,
    this.impressoEm,
  });

  factory DebitoDoImovel.deJson(Map<String, dynamic> j) => DebitoDoImovel(
    matricula: j['matricula'] as String,
    nomeTitular: j['nomeTitular'] as String,
    total: (j['total'] as num).toDouble(),
    posicaoEm: DateTime.parse(j['posicaoEm'] as String),
    recebedor: j['recebedor'] as String?,
    faturas: [for (final f in j['faturas'] as List) FaturaEmAberto.deJson(f as Map<String, dynamic>)],
    impressoEm: j['impressoEm'] == null ? null : DateTime.parse(j['impressoEm'] as String),
  );

  /// Dias depois dos quais a posição é tratada como desatualizada.
  static const diasPosicaoAtual = 3;

  final String matricula;
  final String nomeTitular;
  final double total;

  /// Quando a concessionária mandou esta posição.
  final DateTime posicaoEm;

  /// Nome do recebedor do Pix; nulo sem chave cadastrada.
  final String? recebedor;
  final List<FaturaEmAberto> faturas;

  /// Última impressão nesta OS (do servidor, ou deste celular).
  final DateTime? impressoEm;

  /// O titular pode ter pago depois da importação.
  bool desatualizado(DateTime agora) => agora.difference(posicaoEm) > const Duration(days: diasPosicaoAtual);

  DebitoDoImovel comImpressao(DateTime quando) => DebitoDoImovel(
    matricula: matricula,
    nomeTitular: nomeTitular,
    total: total,
    posicaoEm: posicaoEm,
    recebedor: recebedor,
    faturas: faturas,
    impressoEm: quando,
  );

  Map<String, Object?> paraJson() => {
    'matricula': matricula,
    'nomeTitular': nomeTitular,
    'total': total,
    'posicaoEm': posicaoEm.toUtc().toIso8601String(),
    'recebedor': recebedor,
    'faturas': [for (final f in faturas) f.paraJson()],
    'impressoEm': impressoEm?.toUtc().toIso8601String(),
  };
}

class FaturaEmAberto {
  const FaturaEmAberto({
    required this.referencia,
    required this.vencimento,
    required this.valor,
    required this.codigoBarras,
    required this.linhaDigitavel,
    this.pix,
  });

  factory FaturaEmAberto.deJson(Map<String, dynamic> j) => FaturaEmAberto(
    referencia: j['referencia'] as String,
    vencimento: DateTime.parse(j['vencimento'] as String),
    valor: (j['valor'] as num).toDouble(),
    codigoBarras: j['codigoBarras'] as String,
    linhaDigitavel: j['linhaDigitavel'] as String,
    pix: j['pix'] as String?,
  );

  /// "2026-10".
  final String referencia;
  final DateTime vencimento;
  final double valor;

  /// Os 44 dígitos (código de barras impresso).
  final String codigoBarras;
  final String linhaDigitavel;

  /// Pix copia-e-cola (QR Code); nulo sem chave recebedora.
  final String? pix;

  /// "10/2026".
  String get referenciaCurta {
    final partes = referencia.split('-');
    return partes.length == 2 ? '${partes[1]}/${partes[0]}' : referencia;
  }

  Map<String, Object?> paraJson() => {
    'referencia': referencia,
    'vencimento':
        '${vencimento.year.toString().padLeft(4, '0')}-${vencimento.month.toString().padLeft(2, '0')}-${vencimento.day.toString().padLeft(2, '0')}',
    'valor': valor,
    'codigoBarras': codigoBarras,
    'linhaDigitavel': linhaDigitavel,
    'pix': pix,
  };
}

/// Impressão do débito feita no celular, na fila até o servidor registrar (ADR 0054 do back-end).
class ImpressaoDeDebito {
  const ImpressaoDeDebito({
    required this.id,
    required this.osId,
    required this.total,
    required this.faturas,
    required this.ocorridoEm,
  });

  factory ImpressaoDeDebito.deJson(Map<String, dynamic> j) => ImpressaoDeDebito(
    id: j['id'] as String,
    osId: j['osId'] as String,
    total: (j['total'] as num).toDouble(),
    faturas: (j['faturas'] as num).toInt(),
    ocorridoEm: DateTime.parse(j['ocorridoEm'] as String),
  );

  final String id;
  final String osId;
  final double total;
  final int faturas;
  final DateTime ocorridoEm;

  Map<String, Object?> paraJson() => {
    'id': id,
    'osId': osId,
    'total': total,
    'faturas': faturas,
    'ocorridoEm': ocorridoEm.toUtc().toIso8601String(),
  };
}
