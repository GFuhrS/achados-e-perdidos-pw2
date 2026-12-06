# Achados e Perdidos — PW2

Projeto de Guilherme Fuhr para Programação para Web II, IFRS. Backend em Java 17 e Quarkus com dois microsserviços.

## Como funciona

```mermaid
flowchart LR
    C[Cliente HTTP] --> O[Objeto Service :8081]
    C --> S[Solicitação Service :8082]
    S -- REST Client + JWT --> O
    O --> B1[(objetos_db)]
    S --> B2[(solicitacoes_db)]
```

O Objeto Service cadastra e gerencia objetos encontrados. O Solicitação Service recebe pedidos de devolução, consulta o objeto por REST Client e, ao aprovar, marca o objeto como devolvido. Cada serviço usa uma entidade Panache e seu próprio banco. Os dois bancos ficam no mesmo servidor MySQL do Docker para facilitar a execução. Se o Objeto Service não responder, a aprovação retorna HTTP 503 e a solicitação permanece pendente.

## Requisitos para executar

- JDK 17 ou superior (`java -version`).
- Docker Desktop aberto (`docker compose version`).
- Git para clonar o repositório, ou o ZIP baixado do GitHub.
- Portas 8081, 8082 e 3307 livres. A primeira execução precisa de internet para baixar Maven e dependências.

O Maven já tem um wrapper no projeto; não é necessário instalá-lo. O Docker inicia o MySQL e cria os dois bancos automaticamente com [mysql-init/01-bancos.sql](mysql-init/01-bancos.sql). Não é necessário abrir um programa de banco nem digitar comandos SQL.

## Iniciar no Windows

No PowerShell:

```powershell
git clone https://github.com/GFuhrS/achados-e-perdidos-pw2.git
cd achados-e-perdidos-pw2
java scripts/TokenTool.java init
docker compose up -d
docker compose ps
```

Espere o contêiner `mysql` aparecer como `healthy` no último comando. Na primeira vez, a criação do banco pode levar cerca de um minuto.

Abra **dois outros PowerShells** na pasta do projeto. Deixe os dois abertos durante a apresentação:

```powershell
# Terminal 1 — objetos
cd objeto-service
..\mvnw.cmd quarkus:dev '-Ddebug=false'
```

```powershell
# Terminal 2 — solicitações
cd solicitacao-service
..\mvnw.cmd quarkus:dev '-Ddebug=false'
```

Quando os dois serviços terminarem de iniciar, confira `http://localhost:8081/q/health/ready` e `http://localhost:8082/q/health/ready`. O resultado deve indicar `UP`. Para parar, use `Ctrl+C` em cada serviço e `docker compose down` na raiz do projeto. O volume do Docker conserva os dados entre execuções.

## Apresentação em sala

Com os serviços ligados, abra um terceiro PowerShell na raiz do projeto e execute:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\demo.ps1
```

O roteiro chama os **dez endpoints**: cadastra, lista, consulta e edita um objeto; abre, consulta, lista e aprova uma solicitação; rejeita outra solicitação; altera diretamente o status de um objeto. A linha 8 deve mostrar `solicitação=APROVADA, objeto=DEVOLVIDO`. Isso mostra a comunicação real entre os serviços.

Enquanto o roteiro roda, explique:

1. `:8081` guarda objetos em `objetos_db`; `:8082` guarda solicitações em `solicitacoes_db`.
2. A solicitação guarda o ID do objeto e usa REST Client para consultá-lo; não acessa o banco do outro serviço.
3. O token `User` abre a solicitação; o token `Admin` aprova. O REST Client encaminha o JWT.
4. A aprovação altera o objeto no outro serviço e depois grava `APROVADA`.

Se o professor pedir uma prova de persistência, anote o ID da linha 1, reinicie o Objeto Service e consulte o mesmo objeto. O status `DEVOLVIDO` continuará salvo:

```powershell
$user = java scripts/TokenTool.java token User
curl.exe -i "http://localhost:8081/objetos/ID" -H "Authorization: Bearer $user"
```

Substitua `ID` pelo número anotado.

Para mostrar a tolerância a falhas, prepare outra solicitação pendente:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\demo.ps1 -PrepararFalha
$admin = java scripts/TokenTool.java token Admin
$user = java scripts/TokenTool.java token User
```

Anote o ID exibido em `Falha preparada`. Pare **só** o Objeto Service com `Ctrl+C`. Substitua `ID` pelo número anotado:

```powershell
curl.exe -i -X PUT "http://localhost:8082/solicitacoes/ID/aprovar" -H "Authorization: Bearer $admin"
curl.exe -i "http://localhost:8082/solicitacoes/ID" -H "Authorization: Bearer $user"
```

A primeira resposta deve ser `503`; a segunda deve mostrar `PENDENTE`. Reinicie o Objeto Service com `..\mvnw.cmd quarkus:dev '-Ddebug=false'` no terminal dele e repita a aprovação. O resultado deve ser `APROVADA`.

Para mostrar os requisitos não funcionais, abra `/q/health` e `/q/metrics` em cada porta. As métricas incluem `objetos_cadastrados`, `solicitacoes_criadas` e `solicitacoes_aprovadas`. Os terminais mostram logs das operações. Uma chamada sem JWT recebe 401; uma ação de Admin com token User recebe 403.

## Testar manualmente no Postman

Com os dois serviços ligados, importe [postman/achados-e-perdidos.postman_collection.json](postman/achados-e-perdidos.postman_collection.json) no Postman. Gere os dois tokens na raiz do projeto:

```powershell
java scripts/TokenTool.java token Admin
java scripts/TokenTool.java token User
```

Nas variáveis da coleção, cole o primeiro resultado em `adminToken` e o segundo em `userToken`, **sem** escrever `Bearer`. A coleção já configura esse prefixo e as portas. Os tokens não estão no arquivo do Git.

1. Envie as requisições **01 a 08**, uma de cada vez. Os cadastros 01 e 05 guardam automaticamente os IDs nas variáveis `objetoId` e `solicitacaoId`. O retorno de 01 e 05 é `201`; o de 08 é `200` com `APROVADA`.
2. Repita a requisição **03**: o objeto agora deve estar `DEVOLVIDO`.
3. Para testar rejeição, repita **01** e **05** para criar outro objeto e outra solicitação. Depois envie **09** (`REJEITADA`) e **10** (`DESCARTADO`).
4. Para testar falha, repita **01** e **05**, pare apenas o Objeto Service e envie **08**: deve retornar `503`. Envie **06**: deve continuar `PENDENTE`.

Para testar erros de autorização, envie **02** sem token (`401`) e **01** com `userToken` no lugar de `adminToken` (`403`). Se repetir **08** após uma aprovação concluída, a resposta será `409` porque a solicitação já foi analisada.

Se o professor pedir uma alteração na hora, edite o JSON da requisição antes de enviar. O método, a URL, o JWT e o corpo ficam visíveis no Postman. O mesmo procedimento funciona em outro cliente HTTP.

## Endpoints

| Serviço | Método e caminho | Papel | Função |
| --- | --- | --- | --- |
| Objetos | `POST /objetos` | Admin | Cadastrar |
| Objetos | `GET /objetos?status=&categoria=&titulo=` | User, Admin | Listar e filtrar |
| Objetos | `GET /objetos/{id}` | User, Admin | Consultar |
| Objetos | `PUT /objetos/{id}` | Admin | Editar |
| Objetos | `PUT /objetos/{id}/status` | Admin | Devolver ou descartar |
| Solicitações | `POST /solicitacoes` | User, Admin | Abrir |
| Solicitações | `GET /solicitacoes/{id}` | User, Admin | Consultar |
| Solicitações | `GET /solicitacoes?status=&objetoId=&email=` | Admin | Listar e filtrar |
| Solicitações | `PUT /solicitacoes/{id}/aprovar` | Admin | Aprovar |
| Solicitações | `PUT /solicitacoes/{id}/rejeitar` | Admin | Rejeitar |

Status de objeto: `DISPONIVEL`, `DEVOLVIDO`, `DESCARTADO`. Status de solicitação: `PENDENTE`, `APROVADA`, `REJEITADA`. Recurso ausente retorna 404, dados inválidos 400 e transição proibida 409. O REST Client usa timeout de 2 segundos, até duas novas tentativas e fallback quando há falha de comunicação.

## Testes e JWT

```powershell
.\mvnw.cmd verify
```

Os testes automatizados usam H2 **somente no perfil de teste**. A execução normal usa MySQL. O script `scripts/TokenTool.java` cria chaves locais em `secrets/` e gera tokens de demonstração válidos por oito horas. Não há tela de login; `User` e `Admin` são os papéis usados na API. A pasta `secrets/` não é enviada ao Git.

## Referências

- [Enunciado de PW2](https://pw2.rpmhub.dev/topicos/projeto/enunciado.html) e [rubrica de avaliação](https://pw2.rpmhub.dev/topicos/projeto/rubrica.html).
- [Aula de Hibernate e Panache](https://pw2.rpmhub.dev/topicos/jpa/hibernate.html).
- [Documentação do Quarkus](https://quarkus.io/): REST Client, Panache, JWT, Fault Tolerance, Health e Micrometer.
- Exemplos de aula consultados: `BookStore.zip`, `BookStorePW2 (1).zip` e `CheckoutPayment.zip`. O domínio e os serviços deste projeto foram implementados para Achados e Perdidos.
