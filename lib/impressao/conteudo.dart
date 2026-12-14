/// Conteúdo de um comprovante, independente da linguagem da impressora (ESC/POS ou ZPL).
sealed class Bloco {
  const Bloco();
}

/// Texto que quebra em linhas na largura do papel (por palavra, ou em qualquer ponto no Pix copia-e-cola).
class Texto extends Bloco {
  const Texto(this.texto, {this.centralizado = false, this.negrito = false, this.quebrarEmQualquerPonto = false});

  final String texto;
  final bool centralizado;
  final bool negrito;
  final bool quebrarEmQualquerPonto;
}

/// Duas colunas na mesma linha: a da direita alinhada à direita ("TOTAL ...... R$ 10,00").
class Colunas extends Bloco {
  const Colunas(this.esquerda, this.direita, {this.negrito = false});

  final String esquerda;
  final String direita;
  final bool negrito;
}

class Separador extends Bloco {
  const Separador();
}

/// Uma linha em branco.
class Espaco extends Bloco {
  const Espaco();
}

class Qr extends Bloco {
  const Qr(this.conteudo);

  final String conteudo;
}

/// Código de barras ITF (boleto ou arrecadação), impresso na vertical.
class Barras extends Bloco {
  const Barras(this.digitos);

  final String digitos;
}

/// Linguagem da impressora: Bixolon e a maioria das portáteis falam ESC/POS; as Zebra (ZQ, iMZ, QLn), ZPL.
enum Linguagem {
  escpos('ESC/POS (Bixolon e outras)'),
  zpl('ZPL (Zebra)');

  const Linguagem(this.rotulo);

  final String rotulo;
}

/// Largura útil do papel a 203 dpi.
enum Papel {
  duasPolegadas('2" (58 mm)', 384),
  tresPolegadas('3" (80 mm)', 576);

  const Papel(this.rotulo, this.pontos);

  final String rotulo;
  final int pontos;
}

/// Palpite pelo nome Bluetooth: as Zebra saem de fábrica com o número de série (XXZ…) ou o modelo (ZQ…, iMZ…);
/// as Bixolon com o modelo (SPP-R200III, SPP-R310…). O agente confere na tela da impressora.
({Linguagem linguagem, Papel papel}) palpiteDaImpressora(String nome) {
  final n = nome.toUpperCase();
  final zebra = n.startsWith('XX') || RegExp(r'\b(ZQ|IMZ|QLN|ZR)\d').hasMatch(n) || n.contains('ZEBRA');
  if (zebra) {
    final duas = RegExp(r'(ZQ(1|2|3[01])\d|IMZ2|QLN2|ZR3)').hasMatch(n);
    return (linguagem: Linguagem.zpl, papel: duas ? Papel.duasPolegadas : Papel.tresPolegadas);
  }
  final tres = RegExp(r'R3\d0|R4\d0').hasMatch(n);
  return (linguagem: Linguagem.escpos, papel: tres ? Papel.tresPolegadas : Papel.duasPolegadas);
}

/// Quebra [texto] em linhas de até [colunas] caracteres: por palavra, ou em qualquer ponto.
List<String> quebrar(String texto, int colunas, {bool emQualquerPonto = false}) {
  if (texto.isEmpty) return [''];
  if (emQualquerPonto) {
    return [for (var i = 0; i < texto.length; i += colunas) texto.substring(i, (i + colunas).clamp(0, texto.length))];
  }
  final linhas = <String>[];
  var atual = '';
  for (var palavra in texto.split(' ')) {
    while (palavra.length > colunas) {
      if (atual.isNotEmpty) {
        linhas.add(atual);
        atual = '';
      }
      linhas.add(palavra.substring(0, colunas));
      palavra = palavra.substring(colunas);
    }
    if (atual.isEmpty) {
      atual = palavra;
    } else if (atual.length + 1 + palavra.length <= colunas) {
      atual = '$atual $palavra';
    } else {
      linhas.add(atual);
      atual = palavra;
    }
  }
  if (atual.isNotEmpty) linhas.add(atual);
  return linhas;
}

/// "Esquerda ...... direita" em [colunas]; se não couber, a direita vai para a linha de baixo, alinhada à direita.
List<String> emColunas(String esquerda, String direita, int colunas) {
  final espaco = colunas - esquerda.length - direita.length;
  return espaco >= 1 ? ['$esquerda${' ' * espaco}$direita'] : [...quebrar(esquerda, colunas), direita.padLeft(colunas)];
}

/// Sem acento e só ASCII imprimível: as tabelas de caracteres das impressoras variam.
String ascii(String texto) {
  const de = 'ÀÁÂÃÄÅàáâãäåÈÉÊËèéêëÌÍÎÏìíîïÒÓÔÕÖòóôõöÙÚÛÜùúûüÇçÑñ';
  const para = 'AAAAAAaaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCcNn';
  final saida = StringBuffer();
  for (final r in texto.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    if (i >= 0) {
      saida.write(para[i]);
    } else if (r >= 0x20 && r < 0x7F) {
      saida.write(c);
    } else if (r == 0xAA || r == 0xBA) {
      saida.write('.');
    } else {
      saida.write('?');
    }
  }
  return saida.toString();
}
