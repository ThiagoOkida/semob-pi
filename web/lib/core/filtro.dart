class Filtro {
  static DateTime? ate;

  static String? get iso {
    final d = ate;
    if (d == null) return null;
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static void limpar() => ate = null;
}
