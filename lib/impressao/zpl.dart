import 'dart:convert';
import 'dart:typed_data';

import 'conteudo.dart';
import 'itf.dart';

/// Comprovante em ZPL (Zebra ZQ520, ZQ521 e as demais móveis): uma etiqueta contínua do tamanho do conteúdo, com a
/// fonte F de largura fixa (26 x 13 pontos), o QR Code (^BQ) e o código de barras intercalado 2 de 5 (^B2) girado
/// 90°, ao longo da bobina, com módulo de 2 pontos (0,25 mm).
Uint8List paraZpl(List<Bloco> blocos, Papel papel) {
  const altura = 26;
  const largura = 13;
  const entrelinha = 32;
  final colunas = papel.pontos ~/ largura;
  final corpo = StringBuffer();
  var y = 10;

  void linha(String texto, {bool centro = false, bool negrito = false}) {
    final t = _escapar(texto);
    // Negrito: a fonte F impressa duas vezes, deslocada 1 ponto.
    for (final dx in negrito ? const [0, 1] : const [0]) {
      corpo.write('^FO$dx,$y^AFN,$altura,$largura^FB${papel.pontos},1,0,${centro ? 'C' : 'L'}^FD$t^FS\n');
    }
    y += entrelinha;
  }

  for (final bloco in blocos) {
    switch (bloco) {
      case Texto(:final texto, :final centralizado, :final negrito, :final quebrarEmQualquerPonto):
        for (final l in quebrar(ascii(texto), colunas, emQualquerPonto: quebrarEmQualquerPonto)) {
          linha(l, centro: centralizado, negrito: negrito);
        }
      case Colunas(:final esquerda, :final direita, :final negrito):
        for (final l in emColunas(ascii(esquerda), ascii(direita), colunas)) {
          linha(l, negrito: negrito);
        }
      case Separador():
        corpo.write('^FO0,${y + 8}^GB${papel.pontos},2,2^FS\n');
        y += 24;
      case Espaco():
        y += entrelinha;
      case Qr(:final conteudo):
        final ampliacao = papel == Papel.tresPolegadas ? 7 : 5;
        final lado = ladoDoQr(conteudo.length) * ampliacao;
        // ^BQ põe uma margem de cerca de 10 pontos acima do símbolo.
        corpo.write('^FO${(papel.pontos - lado) ~/ 2},$y^BQN,2,$ampliacao^FDMA,${_escapar(conteudo)}^FS\n');
        y += lado + 30;
      case Barras(:final digitos):
        final modulos = barrasItf(digitos, silencio: 0).fold<int>(0, (n, e) => n + e.largura);
        final comprimento = modulos * 2;
        final barras = papel.pontos * 5 ~/ 6;
        y += 20;
        // ^B2R: girado 90° no sentido horário; a altura das barras vira a largura ocupada no papel.
        corpo.write('^FO${(papel.pontos - barras) ~/ 2},$y^BY2,3.0^B2R,$barras,N,N,N^FD$digitos^FS\n');
        y += comprimento + 30;
    }
  }
  y += 60;
  final zpl = '^XA\n^CI0^MNN^PW${papel.pontos}^LL$y^LH0,0\n$corpo^XZ\n';
  return Uint8List.fromList(latin1.encode(zpl));
}

/// ^ e ~ são prefixos de comando no ZPL: no texto, viram espaço e hífen.
String _escapar(String texto) => texto.replaceAll('^', ' ').replaceAll('~', '-');

/// Lado do QR Code em módulos (modelo 2, correção M, modo byte), para reservar o espaço na etiqueta.
int ladoDoQr(int bytes) {
  const capacidade = [14, 26, 42, 62, 84, 106, 122, 152, 180, 213, 251, 287, 331, 362, 412, 450, 504, 560, 624, 666];
  for (final (i, c) in capacidade.indexed) {
    if (bytes <= c) return 17 + 4 * (i + 1);
  }
  return 17 + 4 * 25;
}
