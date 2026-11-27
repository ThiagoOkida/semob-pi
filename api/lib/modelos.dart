class Usuario {
  Usuario(this.id, this.nome, this.email, this.perfil, this.ativo);

  final String id, nome, email, perfil;
  final bool ativo;

  bool get ehAdmin => perfil == 'admin';

  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'email': email,
        'perfil': perfil,
        'ativo': ativo,
      };
}

const perfisValidos = ['admin', 'funcionario'];
