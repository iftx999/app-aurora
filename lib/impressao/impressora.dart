import 'package:flutter/services.dart';

import 'conteudo.dart';

/// Impressora térmica escolhida pelo agente: endereço Bluetooth, nome, linguagem e largura do papel.
class ImpressoraEscolhida {
  const ImpressoraEscolhida({required this.endereco, required this.nome, required this.linguagem, required this.papel});

  factory ImpressoraEscolhida.deJson(Map<String, dynamic> j) => ImpressoraEscolhida(
    endereco: j['endereco'] as String,
    nome: j['nome'] as String,
    linguagem: Linguagem.values.byName(j['linguagem'] as String),
    papel: Papel.values.byName(j['papel'] as String),
  );

  final String endereco;
  final String nome;
  final Linguagem linguagem;
  final Papel papel;

  Map<String, Object?> paraJson() => {
    'endereco': endereco,
    'nome': nome,
    'linguagem': linguagem.name,
    'papel': papel.name,
  };
}

/// Falha ao imprimir, com a mensagem para o agente.
class FalhaNaImpressao implements Exception {
  const FalhaNaImpressao(this.mensagem);

  final String mensagem;

  @override
  String toString() => mensagem;
}

/// Impressoras Bluetooth pareadas e o envio dos bytes (perfil serial, SPP), pelo código nativo do app
/// (`MainActivity`): sem plugin de terceiros.
class Impressoras {
  const Impressoras();

  static const _canal = MethodChannel('dev.aurora.campo/impressora');

  /// Pareadas no Android (o pareamento é nas configurações de Bluetooth do celular).
  Future<List<({String endereco, String nome})>> pareadas() async {
    try {
      final lista = await _canal.invokeListMethod<Map<dynamic, dynamic>>('pareadas') ?? const [];
      return [for (final i in lista) (endereco: i['endereco'] as String, nome: (i['nome'] as String?) ?? 'Sem nome')];
    } on PlatformException catch (e) {
      throw FalhaNaImpressao(_mensagem(e));
    }
  }

  Future<void> imprimir(String endereco, Uint8List bytes) async {
    try {
      await _canal.invokeMethod<void>('imprimir', {'endereco': endereco, 'bytes': bytes});
    } on PlatformException catch (e) {
      throw FalhaNaImpressao(_mensagem(e));
    }
  }

  static String _mensagem(PlatformException e) => switch (e.code) {
    'SEM_BLUETOOTH' => 'Este celular não tem Bluetooth.',
    'BLUETOOTH_DESLIGADO' => 'Ligue o Bluetooth do celular.',
    'SEM_PERMISSAO' => 'Permita o acesso a dispositivos próximos (Bluetooth) e tente de novo.',
    'NAO_CONECTOU' => 'A impressora não respondeu. Confira se está ligada, com bateria e perto do celular.',
    _ => 'Não deu para imprimir: ${e.message ?? e.code}.',
  };
}
