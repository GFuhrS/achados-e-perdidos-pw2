[README.md](https://github.com/user-attachments/files/35945243/README.md)
# Achados e Perdidos — PW2

Projeto desenvolvido por Guilherme Fuhr para a disciplina de Programação para Web II do IFRS.

Sistema de achados e perdidos baseado em microsserviços REST, destinado ao gerenciamento de objetos encontrados e solicitações de devolução.

## Tecnologias

- Java 17+
- Quarkus
- Hibernate ORM com Panache
- MySQL
- H2 (ambiente de testes)
- Maven
- Docker Compose
- JWT
- REST Client
- SmallRye Fault Tolerance
- Health Check e Micrometer

## Arquitetura

O sistema é composto por dois microsserviços independentes, cada um com seu próprio banco de dados. A comunicação entre os serviços ocorre por meio de requisições REST autenticadas com JWT.

```mermaid
flowchart LR
    C[Cliente HTTP] --> O[Objeto Service :8081]
    C --> S[Solicitação Service :8082]
    S -- REST Client + JWT --> O
    O --> B1[(objetos_db)]
    S --> B2[(solicitacoes_db)]
```

| Serviço | Porta | Responsabilidade | Banco de dados |
| --- | --- | --- | --- |
| Objeto Service | 8081 | Cadastro e gerenciamento de objetos encontrados | `objetos_db` |
| Solicitação Service | 8082 | Gerenciamento de solicitações de devolução | `solicitacoes_db` |

Os bancos de dados são provisionados em uma instância MySQL compartilhada, disponibilizada pelo Docker Compose na porta 3307. A inicialização dos bancos é definida em `mysql-init/01-bancos.sql`.

O projeto disponibiliza exclusivamente APIs REST, sem interface gráfica.

## Execução local

### Requisitos

- JDK 17 ou superior
- Docker com Docker Compose
- Git (para clonagem do repositório)
- Portas 8081, 8082 e 3307 disponíveis

O Maven Wrapper está incluído no repositório.

### Inicialização

Na raiz do projeto:

```bash
git clone https://github.com/GFuhrS/achados-e-perdidos-pw2.git
cd achados-e-perdidos-pw2
java scripts/TokenTool.java init
docker compose up -d
```

A geração das chaves JWT é necessária apenas na configuração inicial. Os microsserviços devem ser iniciados em processos separados após a inicialização do MySQL.

**Linux/macOS**

```bash
# Objeto Service
cd objeto-service
../mvnw quarkus:dev -Ddebug=false
```

```bash
# Solicitação Service (a partir da raiz do projeto)
cd solicitacao-service
../mvnw quarkus:dev -Ddebug=false
```

**Windows (PowerShell)**

```powershell
# Objeto Service
cd objeto-service
..\mvnw.cmd quarkus:dev '-Ddebug=false'
```

```powershell
# Solicitação Service (a partir da raiz do projeto)
cd solicitacao-service
..\mvnw.cmd quarkus:dev '-Ddebug=false'
```

Para encerrar o ambiente, os processos dos microsserviços devem ser finalizados e o comando `docker compose down` executado na raiz. Os dados permanecem armazenados no volume do Docker.

## Autenticação e autorização

As APIs utilizam autenticação JWT e controle de acesso baseado em papéis.

| Papel | Permissões |
| --- | --- |
| `User` | Consulta de objetos e abertura e consulta de solicitações |
| `Admin` | Gerenciamento de objetos e solicitações, incluindo aprovação e rejeição |

O utilitário `scripts/TokenTool.java` disponibiliza a geração de tokens para uso local:

```bash
java scripts/TokenTool.java token User
java scripts/TokenTool.java token Admin
```

As requisições autenticadas utilizam o cabeçalho `Authorization: Bearer <token>`. Os tokens de demonstração possuem validade de oito horas. As chaves locais são armazenadas em `secrets/`, diretório não versionado.

## Endpoints

### Objeto Service

Base URL: `http://localhost:8081`

| Método | Endpoint | Papel | Descrição |
| --- | --- | --- | --- |
| POST | `/objetos` | Admin | Cadastrar objeto |
| GET | `/objetos` | User, Admin | Listar objetos |
| GET | `/objetos/{id}` | User, Admin | Consultar objeto |
| PUT | `/objetos/{id}` | Admin | Atualizar objeto |
| PUT | `/objetos/{id}/status` | Admin | Alterar status do objeto |

Filtros disponíveis na listagem: `status`, `categoria` e `titulo`.

### Solicitação Service

Base URL: `http://localhost:8082`

| Método | Endpoint | Papel | Descrição |
| --- | --- | --- | --- |
| POST | `/solicitacoes` | User, Admin | Criar solicitação |
| GET | `/solicitacoes` | Admin | Listar solicitações |
| GET | `/solicitacoes/{id}` | User, Admin | Consultar solicitação |
| PUT | `/solicitacoes/{id}/aprovar` | Admin | Aprovar solicitação |
| PUT | `/solicitacoes/{id}/rejeitar` | Admin | Rejeitar solicitação |

Filtros disponíveis na listagem: `status`, `objetoId` e `email`.

## Regras de negócio

Os objetos possuem três estados: `DISPONIVEL`, `DEVOLVIDO` e `DESCARTADO`.

As solicitações possuem três estados: `PENDENTE`, `APROVADA` e `REJEITADA`.

A aprovação de uma solicitação envolve a comunicação com o Objeto Service para alteração do status do objeto para `DEVOLVIDO`. Transições inválidas e aprovações duplicadas retornam HTTP 409.

### Tolerância a falhas

A comunicação entre os microsserviços utiliza timeout de dois segundos, até duas novas tentativas e fallback em caso de falha. Quando o Objeto Service está indisponível durante uma aprovação, a operação retorna HTTP 503 e a solicitação permanece pendente.

### Respostas HTTP

| Código | Descrição |
| --- | --- |
| 200 | Operação concluída |
| 201 | Recurso criado |
| 400 | Dados inválidos |
| 401 | Autenticação ausente ou inválida |
| 403 | Permissão insuficiente |
| 404 | Recurso não encontrado |
| 409 | Conflito com as regras de negócio |
| 503 | Serviço indisponível |

## Monitoramento

| Serviço | Health Check | Readiness | Métricas |
| --- | --- | --- | --- |
| Objetos | `/q/health` | `/q/health/ready` | `/q/metrics` |
| Solicitações | `/q/health` | `/q/health/ready` | `/q/metrics` |

Métricas personalizadas:

- `objetos_cadastrados_total`
- `solicitacoes_criadas_total`
- `solicitacoes_aprovadas_total`

Os contadores representam as operações realizadas desde a inicialização do respectivo serviço.

## Testes

Os testes automatizados utilizam H2 no perfil de teste, independentemente do MySQL utilizado na execução normal. A execução ocorre na raiz do projeto, com os microsserviços locais desligados para evitar conflitos de portas.

```bash
./mvnw verify
```

No Windows:

```powershell
.\mvnw.cmd verify
```

O repositório também disponibiliza uma [coleção Postman](postman/achados-e-perdidos.postman_collection.json) para testes das APIs, com as seguintes variáveis:

| Variável | Descrição |
| --- | --- |
| `objetosUrl` | `http://localhost:8081` |
| `solicitacoesUrl` | `http://localhost:8082` |
| `adminToken` | JWT com papel Admin |
| `userToken` | JWT com papel User |
| `objetoId` | ID do objeto cadastrado |
| `solicitacaoId` | ID da solicitação criada |

O script `scripts/demo.ps1` disponibiliza um fluxo de demonstração dos dez endpoints em PowerShell, além do cenário de indisponibilidade do Objeto Service.


**Para rodar: (comoo docker aberto)**
Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"

cd "$HOME\achados-e-perdidos-pw2"

java scripts/TokenTool.java init

docker compose up -d

docker compose ps

# PowerShell 2
cd "$HOME\achados-e-perdidos-pw2\objeto-service"
..\mvnw.cmd quarkus:dev '-Ddebug=false'

# PowerShell 3
cd "$HOME\achados-e-perdidos-pw2\solicitacao-service"
..\mvnw.cmd quarkus:dev '-Ddebug=false'

# PowerShell 4
cd "$HOME\achados-e-perdidos-pw2"

powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\demo.ps1

java scripts/TokenTool.java token Admin

java scripts/TokenTool.java token User

curl.exe http://localhost:8081/q/health

curl.exe http://localhost:8082/q/health

curl.exe http://localhost:8081/q/metrics

curl.exe http://localhost:8082/q/metrics

# Parar os dois microsserviços com Ctrl+C
.\mvnw.cmd verify

# Desligar o banco
docker compose down

## Referências

- [Enunciado do projeto](https://pw2.rpmhub.dev/topicos/projeto/enunciado.html)
- [Rubrica de avaliação](https://pw2.rpmhub.dev/topicos/projeto/rubrica.html)
- [Hibernate e Panache — material da disciplina](https://pw2.rpmhub.dev/topicos/jpa/hibernate.html)
- [Documentação do Quarkus](https://quarkus.io/)
