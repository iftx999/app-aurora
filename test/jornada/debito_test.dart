import 'dart:convert';

import 'package:aurora_campo/app/dependencias.dart';
import 'package:aurora_campo/autenticacao/cofre.dart';
import 'package:aurora_campo/dados/api/erros.dart';
import 'package:aurora_campo/dados/local/arquivos_de_foto.dart';
import 'package:aurora_campo/dados/local/armazem_do_dia.dart';
import 'package:aurora_campo/dados/modelos/dia.dart';
import 'package:aurora_campo/impressao/conteudo.dart';
import 'package:aurora_campo/impressao/impressora.dart';
import 'package:aurora_campo/jornada/controle_do_dia.dart';
import 'package:aurora_campo/sincronizacao/controle_da_fila.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../apoio.dart';

Map<String, dynamic> debitoJson({DateTime? impressoEm}) => {
  'matricula': '2001002',
  'nomeTitular': 'Maria da Conceição',
  'total': 123.45,
  'posicaoEm': DateTime.utc(2026, 11, 17, 9).toIso8601String(),
  'recebedor': 'SANEAMENTO AGUA LIMPA',
  'faturas': [
    {
      'referencia': '2026-10',
      'vencimento': '2026-11-15',
      'valor': 123.45,
      'codigoBarras': '82680000001234500012026110000000001234567000',
      'linhaDigitavel': '82680000001-8 23450001202-1 61100000000-4 01234567000-9',
      'pix': null,
    },
  ],
  'impressoEm': impressoEm?.toIso8601String(),
};

void main() {
  late ApiFalsa api;
  late ArmazemEmMemoria armazem;
  late ImpressorasFalsas impressoras;
  ProviderContainer? aberto;
  ProviderContainer container() => aberto!;
  ControleDoDia controle() => container().read(controleDoDiaProvider.notifier);
  OrdemDoDia ordem(String id) => container().read(controleDoDiaProvider).pacote!.ordens.firstWhere((o) => o.id == id);

  Future<void> emJornada() async {
    armazem.pacote = (
      pacote: pacoteJson(
        ordens: [
          ordemJson('a', sequencia: 1, debito: debitoJson()),
          ordemJson('b', sequencia: 2),
        ],
      ),
      baixadoEm: agoraDosTestes,
    );
    api.respostasDoPacote.add(pacoteJson(diferenca: true, ordens: const [], ids: const ['a', 'b']));
    aberto = ProviderContainer(
      overrides: [
        apiCampoProvider.overrideWithValue(api),
        armazemProvider.overrideWithValue(armazem),
        arquivosDeFotoProvider.overrideWithValue(ArquivosEmMemoria()),
        localizacaoProvider.overrideWithValue(GpsFalso()),
        fonteDePosicoesProvider.overrideWithValue(PosicoesFalsas()),
        aparelhoProvider.overrideWithValue(AparelhoFalso()),
        relogioProvider.overrideWithValue(() => agoraDosTestes),
        cofreProvider.overrideWithValue(CofreEmMemoria()),
        impressorasProvider.overrideWithValue(impressoras),
      ],
    );
    container().listen(controleDoDiaProvider, (_, _) {});
    container().listen(filaProvider, (_, _) {});
    await controle().carregar();
  }

  const zebra = ImpressoraEscolhida(
    endereco: '00:11:22:33:44:55',
    nome: 'ZQ521',
    linguagem: Linguagem.zpl,
    papel: Papel.tresPolegadas,
  );

  setUp(() {
    api = ApiFalsa(equipes: equipesDeTeste);
    armazem = ArmazemEmMemoria();
    impressoras = ImpressorasFalsas();
  });

  tearDown(() {
    aberto?.dispose();
    aberto = null;
  });

  test('o débito vem no pacote só na OS do imóvel com débito', () async {
    await emJornada();
    expect(ordem('a').debito?.nomeTitular, 'Maria da Conceição');
    expect(ordem('a').debito?.faturas.single.referenciaCurta, '10/2026');
    expect(ordem('b').debito, isNull);
  });

  test('sem impressora escolhida, não imprime nem registra', () async {
    await emJornada();
    expect(await controle().imprimirDebito('a'), contains('Escolha a impressora'));
    expect(impressoras.enviados, isEmpty);
    expect(armazem.filaDeImpressoes, isEmpty);
  });

  test('OS sem débito', () async {
    await emJornada();
    armazem.impressora = zebra;
    expect(await controle().imprimirDebito('b'), contains('não tem débito'));
  });

  test('imprime em ZPL na Zebra, marca a OS e registra no servidor', () async {
    await emJornada();
    armazem.impressora = zebra;
    expect(await controle().imprimirDebito('a'), isNull);
    final enviado = impressoras.enviados.single;
    expect(enviado.endereco, '00:11:22:33:44:55');
    final zpl = latin1.decode(enviado.bytes);
    expect(zpl, startsWith('^XA'));
    expect(zpl, contains('Maria da Conceicao'));
    expect(ordem('a').debito?.impressoEm, agoraDosTestes);
    await container().read(filaProvider.notifier).sincronizador.enviar();
    await pumpEventQueue();
    final registrada = api.impressoes.single;
    expect(registrada.osId, 'a');
    expect(registrada.total, 123.45);
    expect(registrada.faturas, 1);
    expect(armazem.filaDeImpressoes, isEmpty);
  });

  test('Bixolon recebe ESC/POS', () async {
    await emJornada();
    armazem.impressora = const ImpressoraEscolhida(
      endereco: 'AA:BB',
      nome: 'SPP-R200III',
      linguagem: Linguagem.escpos,
      papel: Papel.duasPolegadas,
    );
    expect(await controle().imprimirDebito('a'), isNull);
    expect(impressoras.enviados.single.bytes.take(2), [0x1B, 0x40]);
  });

  test('impressora desligada: mostra o motivo e não registra', () async {
    await emJornada();
    armazem.impressora = zebra;
    impressoras.falha = const FalhaNaImpressao('A impressora não respondeu.');
    expect(await controle().imprimirDebito('a'), 'A impressora não respondeu.');
    expect(armazem.filaDeImpressoes, isEmpty);
    expect(ordem('a').debito?.impressoEm, isNull);
  });

  test('sem sinal: a impressão fica na fila e vai quando a conexão volta', () async {
    await emJornada();
    armazem.impressora = zebra;
    api.semSinal = true;
    expect(await controle().imprimirDebito('a'), isNull);
    await pumpEventQueue();
    expect(armazem.filaDeImpressoes, hasLength(1));
    expect(api.impressoes, isEmpty);
    api.semSinal = false;
    await container().read(filaProvider.notifier).sincronizador.enviar();
    await pumpEventQueue();
    expect(api.impressoes, hasLength(1));
    expect(armazem.filaDeImpressoes, isEmpty);
  });

  test('recusa definitiva do servidor tira da fila; servidor fora mantém', () async {
    await emJornada();
    armazem.impressora = zebra;
    api.erroNaImpressao = const ErroDaApi(503, 'Fora do ar');
    await controle().imprimirDebito('a');
    await pumpEventQueue();
    expect(armazem.filaDeImpressoes, hasLength(1));
    api.erroNaImpressao = const ErroDaApi(422, 'OS de outra equipe');
    await container().read(filaProvider.notifier).sincronizador.enviar();
    await pumpEventQueue();
    expect(armazem.filaDeImpressoes, isEmpty);
  });
}
