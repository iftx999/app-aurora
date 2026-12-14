import 'dart:convert';

import 'package:aurora_campo/dados/modelos/debito.dart';
import 'package:aurora_campo/impressao/comprovante_de_debito.dart';
import 'package:aurora_campo/impressao/conteudo.dart';
import 'package:aurora_campo/impressao/escpos.dart';
import 'package:aurora_campo/impressao/itf.dart';
import 'package:aurora_campo/impressao/zpl.dart';
import 'package:flutter_test/flutter_test.dart';

const _pix =
    '00020126580014br.gov.bcb.pix0136123e4567-e12b-12d1-a456-426655440000'
    '5204000053039865802BR5913Fulano de Tal6008BRASILIA62070503***63041D3D';

final _debito = DebitoDoImovel(
  matricula: '2001002',
  nomeTitular: 'Maria da Conceição',
  total: 274.20,
  posicaoEm: DateTime.utc(2026, 12, 14, 10),
  recebedor: 'SANEAMENTO AGUA LIMPA',
  faturas: [
    FaturaEmAberto(
      referencia: '2026-10',
      vencimento: DateTime(2026, 11, 15),
      valor: 123.45,
      codigoBarras: '82680000001234500012026110000000001234567000',
      linhaDigitavel: '82680000001-8 23450001202-1 61100000000-4 01234567000-9',
      pix: _pix,
    ),
    FaturaEmAberto(
      referencia: '2026-11',
      vencimento: DateTime(2026, 12, 15),
      valor: 150.75,
      codigoBarras: '00193123400000150750000002026110012345678901',
      linhaDigitavel: '00190.00009 02026.110011 23456.789017 3 12340000015075',
    ),
  ],
);

List<Bloco> _comprovante() => comprovanteDeDebito(
  debito: _debito,
  endereco: 'Rua das Flores, 10',
  numeroDaOs: 1234,
  impressoEm: DateTime.utc(2026, 12, 14, 15),
);

void main() {
  group('ITF', () {
    test('largura do código de 44 dígitos: início, 22 pares e fim', () {
      final e = barrasItf('82680000001234500012026110000000001234567000', silencio: 0);
      final modulos = e.fold<int>(0, (n, x) => n + x.largura);
      // Início 4, cada par 2 x (2 largos de 3 + 3 estreitos) = 18, fim 3 + 1 + 1.
      expect(modulos, 4 + 22 * 18 + 5);
      expect(e.where((x) => x.largura > 0).first.barra, isTrue);
    });

    test('padrão do par "00": barras e espaços estreito-estreito-largo-largo-estreito', () {
      final e = barrasItf('00', silencio: 0);
      final par = e.skip(4 + 1).take(10).map((x) => x.largura).toList();
      expect(par, [1, 1, 1, 1, 3, 3, 3, 3, 1, 1]);
    });

    test('recusa quantidade ímpar ou letras', () {
      expect(() => barrasItf('123'), throwsArgumentError);
      expect(() => barrasItf('12a4'), throwsArgumentError);
    });
  });

  test('texto sem acento, quebra por palavra e colunas', () {
    expect(ascii('João Conceição nº 5'), 'Joao Conceicao n. 5');
    expect(quebrar('Este comprovante NAO vale como quitacao', 16), ['Este comprovante', 'NAO vale como', 'quitacao']);
    expect(quebrar('ABCDEFGH', 3, emQualquerPonto: true), ['ABC', 'DEF', 'GH']);
    expect(emColunas('TOTAL', r'R$ 1,00', 16), [r'TOTAL    R$ 1,00']);
  });

  group('ESC/POS (Bixolon)', () {
    test('2": titular, faturas, total, um QR, códigos de barras e aviso, em 32 colunas', () {
      final bytes = paraEscpos(_comprovante(), Papel.duasPolegadas);
      final texto = latin1.decode(bytes, allowInvalid: true);
      expect(texto, contains('Titular: Maria da Conceicao'));
      expect(texto, contains('Imovel: Rua das Flores, 10'));
      expect(texto, contains('10/2026 15/11/2026'));
      expect(texto, contains('274,20'));
      expect(texto, contains('82680000001-8 23450001202-1'));
      expect(texto, contains('NAO vale como'));
      // Um QR (5 comandos GS ( k: modelo, tamanho, correção, dados, imprimir), só na fatura com Pix.
      expect(_contar(bytes, [0x1D, 0x28, 0x6B]), 5);
      expect(_contar(bytes, [0x1D, 0x76, 0x30]), greaterThanOrEqualTo(2));
      for (final l in _linhasDeTexto(texto)) {
        expect(l.length, lessThanOrEqualTo(32), reason: l);
      }
    });

    test('3": 48 colunas', () {
      final texto = latin1.decode(paraEscpos(_comprovante(), Papel.tresPolegadas), allowInvalid: true);
      expect(_linhasDeTexto(texto).map((l) => l.length).reduce((a, b) => a > b ? a : b), 48);
    });
  });

  group('ZPL (Zebra ZQ520/ZQ521)', () {
    test('etiqueta contínua de 3" com QR, ITF girado e o texto', () {
      final zpl = latin1.decode(paraZpl(_comprovante(), Papel.tresPolegadas));
      expect(zpl, startsWith('^XA'));
      expect(zpl.trim(), endsWith('^XZ'));
      expect(zpl, contains('^PW576'));
      expect(zpl, contains('^MNN'));
      expect(zpl, contains('^FDTitular: Maria da Conceicao^FS'));
      expect(zpl, contains('^BQN,2,7^FDMA,$_pix^FS'));
      expect(RegExp(r'\^B2R').allMatches(zpl), hasLength(2));
      expect(zpl, contains('^BY2,3.0^B2R,480,N,N,N^FD82680000001234500012026110000000001234567000^FS'));
      // O comprimento da etiqueta cobre o último campo.
      final ll = int.parse(RegExp(r'\^LL(\d+)').firstMatch(zpl)!.group(1)!);
      final ultimoY = RegExp(r'\^FO\d+,(\d+)').allMatches(zpl).map((m) => int.parse(m.group(1)!)).last;
      expect(ll, greaterThan(ultimoY));
      // Cada texto cabe nas 44 colunas da fonte F em 576 pontos.
      for (final m in RegExp(r'\^AFN[^\^]*\^FB[^\^]*\^FD([^\^]*)\^FS').allMatches(zpl)) {
        expect(m.group(1)!.length, lessThanOrEqualTo(44), reason: m.group(1));
      }
    });

    test('2": largura de 384 pontos', () {
      expect(latin1.decode(paraZpl(_comprovante(), Papel.duasPolegadas)), contains('^PW384'));
    });

    test('lado do QR pela quantidade de bytes', () {
      expect(ladoDoQr(14), 21);
      expect(ladoDoQr(150), 17 + 4 * 8);
    });
  });

  test('palpite da impressora pelo nome Bluetooth', () {
    expect(palpiteDaImpressora('XXZKJ193401234'), (linguagem: Linguagem.zpl, papel: Papel.tresPolegadas));
    expect(palpiteDaImpressora('ZQ521'), (linguagem: Linguagem.zpl, papel: Papel.tresPolegadas));
    expect(palpiteDaImpressora('ZQ310'), (linguagem: Linguagem.zpl, papel: Papel.duasPolegadas));
    expect(palpiteDaImpressora('SPP-R200III'), (linguagem: Linguagem.escpos, papel: Papel.duasPolegadas));
    expect(palpiteDaImpressora('SPP-R310'), (linguagem: Linguagem.escpos, papel: Papel.tresPolegadas));
  });

  test('posição com mais de 3 dias está desatualizada', () {
    final d = DebitoDoImovel(
      matricula: '1',
      nomeTitular: 'X',
      total: 1,
      posicaoEm: DateTime.utc(2026, 12, 10, 12),
      faturas: const [],
    );
    expect(d.desatualizado(DateTime.utc(2026, 12, 13, 11)), isFalse);
    expect(d.desatualizado(DateTime.utc(2026, 12, 13, 13)), isTrue);
  });
}

/// Linhas impressas como texto (sem as que carregam comandos ou imagem).
Iterable<String> _linhasDeTexto(String texto) =>
    texto.split('\n').where((l) => !l.contains('\x1D') && !l.contains('\x1B'));

int _contar(List<int> bytes, List<int> padrao) {
  var n = 0;
  for (var i = 0; i + padrao.length <= bytes.length; i++) {
    var igual = true;
    for (var j = 0; j < padrao.length; j++) {
      if (bytes[i + j] != padrao[j]) {
        igual = false;
        break;
      }
    }
    if (igual) n++;
  }
  return n;
}
