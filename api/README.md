# API SEMOB (Dart + Shelf + MongoDB)

Fica entre o app Flutter e o banco. Só ela tem a senha do banco e a chave de criptografia.

## Rodar
```
cd api
cp ../db/.env .env        # reaproveita URI, banco e ENCRYPTION_KEY
echo "" >> .env
echo "JWT_SECRET=$(openssl rand -base64 48)" >> .env
dart pub get
dart run bin/server.dart
```
Teste: abra http://127.0.0.1:8080/saude (deve responder `{"ok":true}`).

## Rotas
| Método | Rota | Quem |
|---|---|---|
| GET | /saude | público |
| POST | /auth/login | público (limitado a 5 falhas / 15 min) |
| GET | /auth/me | qualquer usuário logado |
| GET | /indicadores/visao-geral?de=AAAA-MM-DD&ate=AAAA-MM-DD | qualquer usuário logado |
| GET | /indicadores/demanda, /receita, /quilometragem, /ocorrencias, /conferencia (mesmos parâmetros de data) | qualquer usuário logado |
| GET | /importacoes | qualquer usuário logado |
| POST | /importacoes (corpo = arquivo HTML, cabeçalho X-Nome-Arquivo), /importacoes/:id/aprovar, /importacoes/:id/recusar | só admin |
| GET, POST | /usuarios | só admin |
| PATCH | /usuarios/:id | só admin |

## Segurança
- Senha: bcrypt (custo 12). Nome e e-mail: AES-256-GCM; busca por e-mail via HMAC.
- Token JWT assinado (HS256) com validade curta; a cada pedido o usuário é relido do banco (desativar vale na hora).
- Perfil checado no servidor. Erros internos nunca vão para o cliente.
- CORS restrito, cabeçalhos de segurança, corpo limitado a 16 KB, API ouvindo só em 127.0.0.1 por padrão.
- Auditoria (coleção `auditoria`) sem dados pessoais.
- Em produção: colocar atrás de HTTPS (proxy) e fixar o IP no Atlas.
