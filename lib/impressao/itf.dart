/// Código de barras ITF (intercalado 2 de 5), o dos boletos e das contas de concessionárias (FEBRABAN).
///
/// Devolve a sequência de elementos, alternando barra e espaço a partir de uma barra, com a largura de cada um em
/// módulos (estreito = 1, largo = [largo]). Começa e termina com a zona de silêncio em branco.
List<({bool barra, int largura})> barrasItf(String digitos, {int largo = 3, int silencio = 10}) {
  if (digitos.isEmpty || digitos.length.isOdd || !RegExp(r'^\d+$').hasMatch(digitos)) {
    throw ArgumentError('ITF precisa de uma quantidade par de dígitos');
  }
  // Estreito (0) ou largo (1) de cada uma das 5 barras de cada dígito.
  const padroes = ['00110', '10001', '01001', '11000', '00101', '10100', '01100', '00011', '10010', '01010'];
  final elementos = <({bool barra, int largura})>[(barra: false, largura: silencio)];
  void adicionar(bool barra, int largura) => elementos.add((barra: barra, largura: largura));
  // Início: barra, espaço, barra, espaço, todos estreitos.
  for (var i = 0; i < 4; i++) {
    adicionar(i.isEven, 1);
  }
  for (var i = 0; i < digitos.length; i += 2) {
    final barras = padroes[int.parse(digitos[i])];
    final espacos = padroes[int.parse(digitos[i + 1])];
    for (var j = 0; j < 5; j++) {
      adicionar(true, barras[j] == '1' ? largo : 1);
      adicionar(false, espacos[j] == '1' ? largo : 1);
    }
  }
  // Fim: barra larga, espaço, barra.
  adicionar(true, largo);
  adicionar(false, 1);
  adicionar(true, 1);
  adicionar(false, silencio);
  return elementos;
}
