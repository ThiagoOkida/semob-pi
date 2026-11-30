class Kpi {
  const Kpi(this.label, this.value, this.sub, {this.unit, this.of, this.conferido = true});
  final String label, value, sub;
  final String? unit, of;
  final bool conferido;
}

class DayPoint {
  const DayPoint(this.date, this.total, this.free, this.paid);
  final DateTime date;
  final double total, free, paid;
}

class ReceitaDia {
  const ReceitaDia(this.date, this.catraca, this.antecipada);
  final DateTime date;
  final double catraca, antecipada;
}

class LinhaKm {
  const LinhaKm(this.code, this.nome, this.viagens, this.km);
  final String code, nome;
  final int viagens;
  final double km;
}

class Ocorrencia {
  const Ocorrencia(this.data, this.linha, this.nome, this.situacao, this.horario);
  final String data, linha, nome, situacao, horario;
}

class TvCard {
  const TvCard(this.label, this.value, this.sub, [this.kind = 'neutral']);
  final String label, value, sub, kind;
}

class TvAlert {
  const TvAlert(this.title, this.text, this.kind);
  final String title, text, kind;
}
