# SEMOB Dash

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)
![Shelf](https://img.shields.io/badge/API-Dart%20Shelf-0175C2)
![MongoDB](https://img.shields.io/badge/MongoDB-Atlas-47A248?logo=mongodb&logoColor=white)
![Node.js](https://img.shields.io/badge/Node.js-%E2%89%A520.12-339933?logo=nodedotjs&logoColor=white)

Painel de operação do transporte coletivo de **São Caetano do Sul**, feito no Projeto Integrador (TTI206 – Desenvolvimento Multiplataformas) do **Instituto Mauá de Tecnologia**, em parceria com a **Secretaria de Mobilidade Urbana (SEMOB-SCS)**.

O SEMOB Dash lê os relatórios reais do sistema Smart Report da SEMOB e transforma os dados de demanda, receita, quilometragem e ocorrências em indicadores visuais, com acesso por perfil e dados pessoais criptografados.

---

## Visão geral

- **Uma base de código para web, iOS e Android**, feita em Flutter, com layout responsivo (barra lateral no desktop, menu hambúrguer no celular).
- **Dados reais da SEMOB**, importados dos relatórios HTML do Smart Report para o MongoDB Atlas.
- **Importação com aprovação:** qualquer usuário envia um relatório, e o administrador baixa, confere e aprova ou recusa antes de os dados entrarem no painel.
- **Filtro de data global:** o botão "Dados até" muda o período de todas as telas.
- **Modo TV:** painel em tela cheia que alterna entre os indicadores principais.
- **Segurança:** senhas com bcrypt, dados pessoais cifrados com AES-256-GCM, login com token JWT e perfil conferido no servidor.

## Telas

| Tela | O que mostra | Quem acessa |
|---|---|---|
| Visão geral | Indicadores principais do período, resumo das linhas com mais quilômetros e ocorrências recentes | Todos |
| Demanda | Passageiros por dia e por faixa horária | Todos |
| Receita | Receita estimada, créditos e vendas | Todos |
| Quilometragem | Quilômetros por linha e cumprimento das viagens | Todos |
| Ocorrências | Viagens não realizadas, não iniciadas ou não terminadas | Todos |
| Conferência | Regras de consistência entre os relatórios | Todos |
| Importações | Envio de relatórios, histórico e filtro por data de envio | Todos enviam; só o administrador baixa, aprova ou recusa |
| Usuários | Cadastro e ativação de usuários | Administrador |
| Modo TV | Apresentação em tela cheia | Todos (tela larga) |

## Arquitetura

```mermaid
flowchart LR
    U[Usuário] --> F[App Flutter<br/>web, iOS e Android]
    F -->|HTTPS + JWT| A[API Dart<br/>Shelf]
    A --> M[(MongoDB Atlas)]
    R[Relatórios HTML<br/>Smart Report] --> I[Importador Node.js]
    I --> M
    F -. envia relatório .-> A
    A -. aprovado pelo admin .-> M
```

O app nunca fala direto com o banco. Só a API conhece a senha do banco e a chave de criptografia.

## Tecnologias

| Camada | Tecnologia |
|---|---|
| Front-end | Flutter (Dart), pacotes `http`, `file_picker` e `web` |
| Back-end | Dart com Shelf e shelf_router |
| Banco de dados | MongoDB Atlas (`mongo_dart` na API e `mongodb` no importador) |
| Autenticação | JWT (HS256) com `dart_jsonwebtoken` |
| Segurança | `bcrypt`, AES-256-GCM e HMAC com `cryptography` |
| Importador | Node.js 20.12 ou superior, com `bcryptjs` |

## Estrutura do repositório

```
semob-pi/
├── web/                 App Flutter (web, iOS e Android)
│   ├── lib/
│   │   ├── core/        tema, rotas, sessão, formatação e filtro de data
│   │   ├── data/        cliente da API, modelos e repositório
│   │   ├── features/    telas (login, visão geral, demanda, receita, ...)
│   │   └── shared/      layout, tabelas, gráficos e download de arquivos
│   └── test/
├── api/                 API Dart (Shelf)
│   ├── bin/server.dart
│   ├── lib/             banco, segurança, serviço e relatórios
│   │   └── rotas/       auth, indicadores, importações, usuários
│   └── tool/            testes de ponta a ponta e conferência de datas
├── db/                  Importador Node.js e scripts do banco
│   └── src/             importar, índices, criar usuário e criptografia
└── docs/                Requisitos, arquitetura e atas
```

## Variáveis de ambiente

Os arquivos `.env` **não vão para o Git**. Cada pasta tem um `.env.example` para copiar.

**`db/.env`**

| Variável | Descrição |
|---|---|
| `MONGODB_URI` | Endereço de conexão do MongoDB Atlas |
| `MONGODB_DB` | Nome do banco (`semob`) |
| `ENCRYPTION_KEY` | Chave dos dados pessoais (`openssl rand -base64 32`) |

**`api/.env`**

| Variável | Descrição |
|---|---|
| `MONGODB_URI`, `MONGODB_DB` | Os mesmos valores do `db/.env` |
| `ENCRYPTION_KEY` | A mesma chave do `db/.env` (senão os dados cifrados não abrem) |
| `JWT_SECRET` | Segredo do token de login (`openssl rand -base64 48`) |
| `JWT_EXPIRA_MIN` | Validade do token em minutos (padrão 60) |
| `API_HOST`, `API_PORT` | Endereço da API (padrão `127.0.0.1:8080`) |
| `CORS_ORIGINS` | Origens permitidas, separadas por vírgula |
| `TARIFA` | Tarifa em reais usada nas estimativas de receita |

## Como rodar

**Pré-requisitos:** Flutter, Dart, Node.js 20.12 ou superior e um cluster no MongoDB Atlas com o seu IP liberado na lista de acesso.

**1. Banco e importador**

```
cd db
npm install
cp .env.example .env
npm run simular
npm run importar
npm run indices
npm run usuario
```

`simular` só lê e conta os arquivos. `importar` grava no banco e pode ser repetido sem duplicar dados. `usuario` cria o primeiro usuário (administrador ou funcionário).

**2. API**

```
cd api
cp .env.example .env
dart pub get
dart run bin/server.dart
```

Teste em `http://127.0.0.1:8080/saude`, que deve responder `{"ok":true}`.

**3. App**

```
cd web
flutter pub get
flutter run -d chrome
```

Para iOS ou Android, abra o simulador e use `flutter run -d <id-do-dispositivo>` (veja os disponíveis com `flutter devices`). Para apontar o app para outra API, use `--dart-define=API_URL=http://endereco:8080`.

## Referência da API

| Método | Rota | Quem acessa |
|---|---|---|
| GET | `/saude` | Público |
| POST | `/auth/login` | Público (limitado a 5 falhas em 15 minutos) |
| GET | `/auth/me` | Usuário logado |
| GET | `/indicadores/visao-geral`, `/demanda`, `/receita`, `/quilometragem`, `/ocorrencias`, `/conferencia` | Usuário logado |
| GET | `/importacoes` | Usuário logado |
| POST | `/importacoes` | Usuário logado (fica pendente) |
| GET | `/importacoes/:id/arquivo` | Administrador |
| POST | `/importacoes/:id/aprovar`, `/importacoes/:id/recusar` | Administrador |
| GET, POST | `/usuarios` | Administrador |

Os indicadores aceitam `?de=AAAA-MM-DD&ate=AAAA-MM-DD`. Sem período, cada tela usa uma janela padrão dos dados mais recentes.

## Dados

Os relatórios do Smart Report são importados para as coleções `resumo_diario`, `cumprimento_turno`, `linhas_diario`, `resumo_faixa`, `partidas_faixa`, `viagens`, `viagens_excecoes`, `passageiros_diario`, `saldos_diario` e `vendas_diario`. As coleções `usuarios`, `importacoes` e `auditoria` controlam acesso, envios e registros de ações. Mais detalhes em [`db/IMPORTADOR.md`](db/IMPORTADOR.md).

## Segurança e LGPD

- Senhas guardadas com **bcrypt**.
- Nome, e-mail e código do motorista guardados **cifrados com AES-256-GCM**; a busca usa um índice HMAC, nunca o dado em claro.
- Token **JWT** com validade curta. A cada pedido o usuário é relido do banco, então desativar uma conta vale na hora.
- **Perfil verificado no servidor**: o app esconde telas, mas quem decide é a API.
- CORS restrito, cabeçalhos de segurança e corpo de requisição limitado.
- Auditoria sem dados pessoais.

## Testes

Com a API rodando:

```
cd api
dart run tool/testar.dart
```

Faz login como administrador e como funcionário e confere as rotas e as permissões de cada perfil. Para comparar os totais da API com os relatórios em datas diferentes:

```
dart run tool/conferir_datas.dart
```

## Equipe

Projeto Integrador, Instituto Mauá de Tecnologia, 2026.

| Integrante | Responsabilidade |
|---|---|
| Ryuji | Front-end e multiplataforma |
| _nome_ | Back-end |
| _nome_ | Banco de dados |
