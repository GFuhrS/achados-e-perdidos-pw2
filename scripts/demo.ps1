param(
    [switch]$PrepararFalha
)

$ErrorActionPreference = 'Stop'
$raizProjeto = Split-Path -Parent $PSScriptRoot
Push-Location $raizProjeto

try {
    Invoke-RestMethod 'http://localhost:8081/q/health/ready' | Out-Null
    Invoke-RestMethod 'http://localhost:8082/q/health/ready' | Out-Null

    java scripts/TokenTool.java init | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Não foi possível preparar as chaves JWT.' }
    $admin = (java scripts/TokenTool.java token Admin).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Não foi possível gerar o token Admin.' }
    $user = (java scripts/TokenTool.java token User).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Não foi possível gerar o token User.' }

    $cabecalhoAdmin = @{ Authorization = "Bearer $admin" }
    $cabecalhoUser = @{ Authorization = "Bearer $user" }
    $sufixo = Get-Date -Format 'yyyyMMdd-HHmmss'
    $data = Get-Date -Format 'yyyy-MM-dd'

    $dadosObjeto = @{
        titulo = "Chave da biblioteca $sufixo"
        descricao = 'Chave com fita verde'
        categoria = 'ACESSORIO'
        localEncontrado = 'Biblioteca'
        dataEncontrado = $data
    }
    $objeto = Invoke-RestMethod 'http://localhost:8081/objetos' -Method Post `
        -Headers $cabecalhoAdmin -ContentType 'application/json' `
        -Body ($dadosObjeto | ConvertTo-Json -Compress)
    Write-Host "1. Objeto cadastrado: id=$($objeto.id), status=$($objeto.status)"

    $listaObjetos = Invoke-RestMethod 'http://localhost:8081/objetos?categoria=ACESSORIO' -Headers $cabecalhoUser
    Write-Host "2. Lista de acessórios: $(@($listaObjetos).Count) registro(s)"
    $consultaObjeto = Invoke-RestMethod "http://localhost:8081/objetos/$($objeto.id)" -Headers $cabecalhoUser
    Write-Host "3. Objeto consultado: $($consultaObjeto.titulo)"

    $dadosObjeto.descricao = 'Chave com fita verde e etiqueta branca'
    $objetoEditado = Invoke-RestMethod "http://localhost:8081/objetos/$($objeto.id)" -Method Put `
        -Headers $cabecalhoAdmin -ContentType 'application/json' `
        -Body ($dadosObjeto | ConvertTo-Json -Compress)
    Write-Host "4. Objeto atualizado: $($objetoEditado.descricao)"

    $dadosSolicitacao = @{
        objetoId = $objeto.id
        nomeSolicitante = 'Ana Silva'
        emailSolicitante = 'ana@example.com'
        comprovacao = 'A chave tem fita verde e etiqueta branca'
    }
    $solicitacao = Invoke-RestMethod 'http://localhost:8082/solicitacoes' -Method Post `
        -Headers $cabecalhoUser -ContentType 'application/json' `
        -Body ($dadosSolicitacao | ConvertTo-Json -Compress)
    Write-Host "5. Solicitação aberta: id=$($solicitacao.id), status=$($solicitacao.status)"

    $consultaSolicitacao = Invoke-RestMethod "http://localhost:8082/solicitacoes/$($solicitacao.id)" -Headers $cabecalhoUser
    Write-Host "6. Solicitação consultada: $($consultaSolicitacao.status)"
    $listaSolicitacoes = Invoke-RestMethod 'http://localhost:8082/solicitacoes?status=PENDENTE' -Headers $cabecalhoAdmin
    Write-Host "7. Lista de solicitações pendentes: $(@($listaSolicitacoes).Count) registro(s)"

    $aprovada = Invoke-RestMethod "http://localhost:8082/solicitacoes/$($solicitacao.id)/aprovar" -Method Put -Headers $cabecalhoAdmin
    $devolvido = Invoke-RestMethod "http://localhost:8081/objetos/$($objeto.id)" -Headers $cabecalhoUser
    if ($aprovada.status -ne 'APROVADA' -or $devolvido.status -ne 'DEVOLVIDO') {
        throw 'A aprovação não atualizou os dois serviços como esperado.'
    }
    Write-Host "8. Aprovação: solicitação=$($aprovada.status), objeto=$($devolvido.status)"

    $dadosObjeto.titulo = "Carteira da biblioteca $sufixo"
    $dadosObjeto.descricao = 'Carteira preta encontrada na biblioteca'
    $outroObjeto = Invoke-RestMethod 'http://localhost:8081/objetos' -Method Post `
        -Headers $cabecalhoAdmin -ContentType 'application/json' `
        -Body ($dadosObjeto | ConvertTo-Json -Compress)
    $dadosSolicitacao.objetoId = $outroObjeto.id
    $dadosSolicitacao.comprovacao = 'A carteira é preta'
    $outraSolicitacao = Invoke-RestMethod 'http://localhost:8082/solicitacoes' -Method Post `
        -Headers $cabecalhoUser -ContentType 'application/json' `
        -Body ($dadosSolicitacao | ConvertTo-Json -Compress)
    $rejeitada = Invoke-RestMethod "http://localhost:8082/solicitacoes/$($outraSolicitacao.id)/rejeitar" -Method Put -Headers $cabecalhoAdmin
    Write-Host "9. Rejeição: solicitação=$($rejeitada.status)"

    $descartado = Invoke-RestMethod "http://localhost:8081/objetos/$($outroObjeto.id)/status" -Method Put `
        -Headers $cabecalhoAdmin -ContentType 'application/json' -Body '{"status":"DESCARTADO"}'
    Write-Host "10. Alteração de status: objeto=$($descartado.status)"

    if ($PrepararFalha) {
        $dadosObjeto.titulo = "Guarda-chuva da biblioteca $sufixo"
        $dadosObjeto.descricao = 'Guarda-chuva azul com cabo de madeira'
        $objetoFalha = Invoke-RestMethod 'http://localhost:8081/objetos' -Method Post `
            -Headers $cabecalhoAdmin -ContentType 'application/json' `
            -Body ($dadosObjeto | ConvertTo-Json -Compress)
        $dadosSolicitacao.objetoId = $objetoFalha.id
        $dadosSolicitacao.comprovacao = 'O cabo é de madeira'
        $pendente = Invoke-RestMethod 'http://localhost:8082/solicitacoes' -Method Post `
            -Headers $cabecalhoUser -ContentType 'application/json' `
            -Body ($dadosSolicitacao | ConvertTo-Json -Compress)
        Write-Host "Falha preparada: solicitação id=$($pendente.id), status=$($pendente.status)"
        Write-Host "Pare o Objeto Service e consulte a solicitação em http://localhost:8082/solicitacoes/$($pendente.id)"
    }

    Write-Host 'Saúde: http://localhost:8081/q/health e http://localhost:8082/q/health'
    Write-Host 'Métricas: http://localhost:8081/q/metrics e http://localhost:8082/q/metrics'
} finally {
    Pop-Location
}
