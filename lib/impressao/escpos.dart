import 'dart:typed_data';

import 'conteudo.dart';
import 'itf.dart';

/// Comprovante em ESC/POS (Bixolon SPP-R e a maioria das portáteis): fonte A de 12 pontos, QR Code nativo e o
/// código de barras como imagem na vertical.
Uint8List paraEscpos(List<Bloco> blocos, Papel papel) {
  final colunas = papel.pontos ~/ 12;
  final b = BytesBuilder()..add([0x1B, 0x40]);
  void alinhar(bool centro) => b.add([0x1B, 0x61, centro ? 1 : 0]);
  void negrito(bool sim) => b.add([0x1B, 0x45, sim ? 1 : 0]);
  void linha(String texto) => b
    ..add(ascii(texto).codeUnits)
    ..addByte(0x0A);

  for (final bloco in blocos) {
    switch (bloco) {
      case Texto(:final texto, :final centralizado, negrito: final n, :final quebrarEmQualquerPonto):
        alinhar(centralizado);
        negrito(n);
        quebrar(ascii(texto), colunas, emQualquerPonto: quebrarEmQualquerPonto).forEach(linha);
        negrito(false);
      case Colunas(:final esquerda, :final direita, negrito: final n):
        alinhar(false);
        negrito(n);
        emColunas(ascii(esquerda), ascii(direita), colunas).forEach(linha);
        negrito(false);
      case Separador():
        alinhar(false);
        linha('-' * colunas);
      case Espaco():
        linha('');
      case Qr(:final conteudo):
        alinhar(true);
        _qr(b, conteudo, modulo: papel == Papel.tresPolegadas ? 7 : 5);
      case Barras(:final digitos):
        alinhar(true);
        _barrasNaVertical(b, barrasItf(digitos), papel.pontos);
    }
  }
  b
    ..add([0x1B, 0x64, 4])
    // Corte parcial (as portáteis sem guilhotina ignoram).
    ..add([0x1D, 0x56, 0x42, 0]);
  return b.toBytes();
}

/// QR Code nativo (GS ( k): modelo 2, tamanho do módulo, correção M, dados e imprimir.
void _qr(BytesBuilder b, String conteudo, {required int modulo}) {
  final dados = ascii(conteudo).codeUnits;
  final n = dados.length + 3;
  b
    ..add([0x1D, 0x28, 0x6B, 4, 0, 0x31, 0x41, 0x32, 0x00])
    ..add([0x1D, 0x28, 0x6B, 3, 0, 0x31, 0x43, modulo])
    ..add([0x1D, 0x28, 0x6B, 3, 0, 0x31, 0x45, 0x31])
    ..add([0x1D, 0x28, 0x6B, n & 0xFF, n >> 8, 0x31, 0x50, 0x30])
    ..add(dados)
    ..add([0x1D, 0x28, 0x6B, 3, 0, 0x31, 0x51, 0x30])
    ..addByte(0x0A);
}

/// Código de barras na vertical, as barras ao longo da bobina: 44 dígitos não cabem na largura com barras que a
/// câmera lê, mas cabem no comprimento. Módulo estreito de 2 pontos (0,25 mm, o mínimo da FEBRABAN).
void _barrasNaVertical(
  BytesBuilder b,
  List<({bool barra, int largura})> elementos,
  int largura, {
  int pontosPorModulo = 2,
}) {
  final bytesPorLinha = largura ~/ 8;
  final altura = largura * 5 ~/ 6;
  final margem = (largura - altura) ~/ 2;
  final cheia = Uint8List(bytesPorLinha);
  for (var x = margem; x < margem + altura; x++) {
    cheia[x >> 3] |= 0x80 >> (x & 7);
  }
  final vazia = Uint8List(bytesPorLinha);
  final imagem = BytesBuilder();
  var linhas = 0;
  for (final e in elementos) {
    for (var i = 0; i < e.largura * pontosPorModulo; i++) {
      imagem.add(e.barra ? cheia : vazia);
      linhas++;
    }
  }
  // GS v 0 em faixas de até 255 linhas (limite de memória de muitas impressoras).
  final todas = imagem.toBytes();
  for (var inicio = 0; inicio < linhas; inicio += 255) {
    final faixa = (linhas - inicio) < 255 ? linhas - inicio : 255;
    b
      ..add([0x1D, 0x76, 0x30, 0, bytesPorLinha & 0xFF, bytesPorLinha >> 8, faixa & 0xFF, faixa >> 8])
      ..add(todas.sublist(inicio * bytesPorLinha, (inicio + faixa) * bytesPorLinha));
  }
}
