#Requires -Version 5.1
#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Nevolus Zabbix Installer (NZI) para Windows: instala e configura o Zabbix Agent2.

.DESCRIPTION
    - Baixa o MSI oficial do Zabbix Agent2 (cdn.zabbix.com) e instala em modo silencioso.
    - Aponta para o cluster Zabbix HA (DC1 + DC2): Server separado por vírgula,
      ServerActive por ponto e vírgula (nós do mesmo cluster).
    - Grava HostMetadata "nzi so=windows [entidade=<código>;]" para o autorregistro.
    - Libera a porta 10050 no Firewall do Windows apenas para os servidores Zabbix.
    - PSK opcional (-PskFile), nunca gravada no repositório.
    - Testa a conexão com os servidores ao final.

.EXAMPLE
    # Simular (não altera nada)
    .\install.ps1 -Entidade nck -DryRun

.EXAMPLE
    # Instalar
    .\install.ps1 -Entidade nck

.EXAMPLE
    # Instalar com PSK de autorregistro e hostname escolhido
    .\install.ps1 -Entidade nck -HostName srv01.cliente.com.br -PskIdentity nzi-autoreg -PskFile C:\temp\nzi.psk

.EXAMPLE
    # Diagnóstico (não altera nada; sai com 1 se achar problema)
    .\install.ps1 -Troubleshoot

.EXAMPLE
    # Reparo: reinstala se a versão estiver errada e reaplica configuração, firewall e serviço
    # (mantém o Hostname e o código do cliente já configurados)
    .\install.ps1 -Repair
#>
[CmdletBinding()]
param(
    # Código curto do cliente (ex.: nck). Vazio = host cai em "Aguardando cliente".
    [string] $Entidade = '',

    # Hostname do agente. Padrão: FQDN da máquina.
    [string] $HostName = '',

    # PSK (opcional): identidade e arquivo com a chave em hexadecimal (32 a 512 caracteres).
    [string] $PskIdentity = '',
    [string] $PskFile = '',

    # Mostra o que seria feito, sem alterar nada.
    [switch] $DryRun,

    # Reinstala mesmo se o Agent2 já estiver na versão desejada.
    [switch] $Force,

    # Diagnóstico: versão, serviço, configuração, porta, firewall, rede e erros recentes. Não altera nada.
    [switch] $Troubleshoot,

    # Reparo: corrige versão, configuração, firewall e serviço, mantendo Hostname e código do cliente.
    [switch] $Repair
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

########################################
# Configuração (mesma do conf/config.sh)
########################################

$NZI_VERSION      = '1.7.1'
$ZABBIX_VERSION   = '7.4'
$ZABBIX_RELEASE   = '7.4.16'      # mesma versão do servidor
$ZABBIX_NODES     = @(
    '177.101.144.42',   # DC1 - zabbixweb-node1
    '177.101.144.43',   # DC1 - zabbixweb-node2
    '177.101.156.68',   # DC2 - dc2-zabbixweb-node1
    '177.101.156.69'    # DC2 - dc2-zabbixweb-node2
)
$AGENT_PORT       = 10050
$ACTIVE_PORT      = 10051
$SERVICE_NAME     = 'Zabbix Agent 2'
$FIREWALL_RULE    = 'NZI - Zabbix Agent2 (10050)'
$INSTALL_DIR      = Join-Path $env:ProgramFiles 'Zabbix Agent 2'
$CONF_FILE        = Join-Path $INSTALL_DIR 'zabbix_agent2.conf'
$LOG_DIR          = Join-Path $env:ProgramData 'NZI'

$ZABBIX_SERVER        = $ZABBIX_NODES -join ','
$ZABBIX_SERVER_ACTIVE = $ZABBIX_NODES -join ';'

########################################
# Saída
########################################

function Write-Info    ($m) { Write-Host "[INFO] $m" -ForegroundColor Cyan }
function Write-Ok      ($m) { Write-Host "[ OK ] $m" -ForegroundColor Green }
function Write-Warn2   ($m) { Write-Host "[WARN] $m" -ForegroundColor Yellow }
function Stop-Nzi      ($m) { Write-Host "[ERRO] $m" -ForegroundColor Red; exit 1 }
function Write-Field   ($k, $v) { Write-Host ('  {0,-16}: {1}' -f $k, $v) }

########################################
# Validações
########################################

function Get-DefaultHostName {
    try {
        $fqdn = [System.Net.Dns]::GetHostEntry([string]::Empty).HostName
        if ($fqdn) { return $fqdn.ToLower() }
    } catch { }
    return $env:COMPUTERNAME.ToLower()
}

function Test-Inputs {
    if ($Entidade -and $Entidade -notmatch '^[a-z0-9][a-z0-9-]{1,31}$') {
        Stop-Nzi "Entidade inválida: '$Entidade'. Use de 2 a 32 caracteres: letras minúsculas, números e hífen."
    }
    # Mesmos caracteres que o Zabbix aceita no nome técnico do host.
    if ($script:HostName -notmatch '^[0-9A-Za-z._ -]{1,128}$') {
        Stop-Nzi "Hostname inválido: '$($script:HostName)'."
    }
    if ([bool]$PskIdentity -ne [bool]$PskFile) {
        Stop-Nzi 'Para usar PSK informe -PskIdentity e -PskFile juntos.'
    }
    if ($PskFile) {
        if (-not (Test-Path -LiteralPath $PskFile)) { Stop-Nzi "Arquivo de PSK não encontrado: $PskFile" }
        $psk = (Get-Content -LiteralPath $PskFile -Raw).Trim()
        if ($psk -notmatch '^[0-9a-fA-F]{32,512}$') { Stop-Nzi 'A PSK precisa ter de 32 a 512 caracteres hexadecimais.' }
    }
}

function Get-HostMetadata {
    $meta = 'nzi so=windows'
    if ($Entidade) { $meta += " entidade=$Entidade;" }   # o ";" evita que "nck" case com "nckx"
    return $meta
}

########################################
# Agente existente
########################################

function Get-InstalledAgent {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -like 'Zabbix Agent*' } |
        Select-Object DisplayName, DisplayVersion, PSChildName
}

########################################
# Instalação
########################################

function Get-MsiUrl {
    $arch = if ([Environment]::Is64BitOperatingSystem) { 'amd64' } else { Stop-Nzi 'Windows 32 bits não é suportado pelo Agent2.' }
    return "https://cdn.zabbix.com/zabbix/binaries/stable/$ZABBIX_VERSION/$ZABBIX_RELEASE/zabbix_agent2-$ZABBIX_RELEASE-windows-$arch-openssl.msi"
}

function Install-Agent {
    $url = Get-MsiUrl
    $msi = Join-Path $env:TEMP "zabbix_agent2-$ZABBIX_RELEASE.msi"
    New-Item -ItemType Directory -Force -Path $LOG_DIR | Out-Null
    $log = Join-Path $LOG_DIR ("msi-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))

    Write-Info "Baixando $url"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $url -OutFile $msi -UseBasicParsing

    $sig = Get-AuthenticodeSignature -FilePath $msi
    if ($sig.Status -ne 'Valid') { Stop-Nzi "Assinatura do MSI inválida ($($sig.Status)). Instalação cancelada." }

    $props = @(
        "SERVER=`"$ZABBIX_SERVER`"",
        "SERVERACTIVE=`"$ZABBIX_SERVER_ACTIVE`"",
        "HOSTNAME=`"$($script:HostName)`"",
        "HOSTMETADATA=`"$(Get-HostMetadata)`"",
        "LISTENPORT=$AGENT_PORT",
        'ENABLEPATH=1'
    )

    Write-Info 'Instalando o Zabbix Agent2 (silencioso)...'
    $msiArgs = @('/i', "`"$msi`"", '/qn', '/norestart', '/l*v', "`"$log`"") + $props
    $p = Start-Process -FilePath msiexec.exe -ArgumentList $msiArgs -Wait -PassThru
    Remove-Item $msi -Force -ErrorAction SilentlyContinue
    if ($p.ExitCode -notin 0, 3010) { Stop-Nzi "msiexec terminou com código $($p.ExitCode). Log: $log" }
    Write-Ok "Agent2 instalado. Log do MSI: $log"
}

########################################
# Configuração no arquivo (vale para instalação nova e para agente já existente,
# porque o MSI não reaplica as propriedades quando o produto já está instalado)
########################################

function Set-ConfParam ([string[]] $lines, [string] $key, [string] $value) {
    $re = "^\s*$([regex]::Escape($key))="
    $found = $false
    $out = foreach ($l in $lines) {
        if ($l -match $re) { if (-not $found) { "$key=$value"; $found = $true } }   # remove duplicadas
        else { $l }
    }
    if (-not $found) { $out = @($out) + "$key=$value" }
    return , @($out)
}

function Set-AgentConfig {
    if (-not (Test-Path -LiteralPath $CONF_FILE)) { Stop-Nzi "Arquivo de configuração não encontrado: $CONF_FILE" }
    $backup = "$CONF_FILE.bak.{0:yyyyMMdd-HHmmss}" -f (Get-Date)
    Copy-Item -LiteralPath $CONF_FILE -Destination $backup

    $lines = Get-Content -LiteralPath $CONF_FILE
    $lines = Set-ConfParam $lines 'Server'       $ZABBIX_SERVER
    $lines = Set-ConfParam $lines 'ServerActive' $ZABBIX_SERVER_ACTIVE
    $lines = Set-ConfParam $lines 'Hostname'     $script:HostName
    $lines = Set-ConfParam $lines 'HostMetadata' (Get-HostMetadata)
    if ($PskFile) {
        $pskTarget = Join-Path $INSTALL_DIR 'nzi.psk'
        # A chave fica só no arquivo, legível apenas por SYSTEM e Administradores.
        Copy-Item -LiteralPath $PskFile -Destination $pskTarget -Force
        icacls $pskTarget /inheritance:r /grant:r 'SYSTEM:R' 'Administrators:F' | Out-Null
        $lines = Set-ConfParam $lines 'TLSConnect'     'psk'
        $lines = Set-ConfParam $lines 'TLSAccept'      'psk'
        $lines = Set-ConfParam $lines 'TLSPSKIdentity' $PskIdentity
        $lines = Set-ConfParam $lines 'TLSPSKFile'     $pskTarget
    }
    Set-Content -LiteralPath $CONF_FILE -Value $lines -Encoding ASCII

    Restart-Service -Name $SERVICE_NAME
    Start-Sleep -Seconds 3
    if ((Get-Service -Name $SERVICE_NAME).Status -ne 'Running') {
        Write-Warn2 'O serviço não voltou com a nova configuração. Restaurando o backup...'
        Copy-Item -LiteralPath $backup -Destination $CONF_FILE -Force
        Restart-Service -Name $SERVICE_NAME
        Stop-Nzi "Configuração revertida. Veja o log em $INSTALL_DIR\zabbix_agent2.log"
    }
    Write-Ok "Configuração gravada em $CONF_FILE (backup: $backup)"
}

function Set-Firewall {
    Get-NetFirewallRule -DisplayName $FIREWALL_RULE -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $FIREWALL_RULE -Direction Inbound -Protocol TCP -LocalPort $AGENT_PORT `
        -RemoteAddress $ZABBIX_NODES -Action Allow -Profile Any | Out-Null
    Write-Ok "Firewall: porta $AGENT_PORT liberada só para $($ZABBIX_NODES -join ', ')"
}

function Test-Service {
    $svc = Get-Service -Name $SERVICE_NAME -ErrorAction SilentlyContinue
    if (-not $svc) { Stop-Nzi "Serviço '$SERVICE_NAME' não encontrado após a instalação." }
    if ($svc.StartType -ne 'Automatic') { Set-Service -Name $SERVICE_NAME -StartupType Automatic }
    if ($svc.Status -ne 'Running') { Start-Service -Name $SERVICE_NAME }
    Write-Ok "Serviço '$SERVICE_NAME' em execução."
}

function Test-Connectivity {
    # No HA do Zabbix só o nó ATIVO escuta a 10051; basta um responder.
    Write-Info "Testando a porta $ACTIVE_PORT (checks ativos e autorregistro)..."
    $up = @(); $down = @()
    foreach ($n in $ZABBIX_NODES) {
        $c = New-Object System.Net.Sockets.TcpClient
        try {
            $open = $c.ConnectAsync($n, $ACTIVE_PORT).Wait(4000) -and $c.Connected
        } catch { $open = $false } finally { $c.Dispose() }
        if ($open) { $up += $n } else { $down += $n }
    }
    $ok = $up.Count
    $script:noActive = ($ok -eq 0)
    if ($ok -eq 0) {
        foreach ($n in $down) { Write-Field $n 'sem resposta' }
        Write-Warn2 "Nenhum servidor respondeu na $ACTIVE_PORT. Libere a SAÍDA TCP $ACTIVE_PORT para os IPs acima (firewall/security group); sem isso não há autorregistro."
    } else {
        Write-Ok "Conexão OK: nó ativo $($up -join ', ') (porta $ACTIVE_PORT)."
        if ($down.Count -gt 0) {
            Write-Info "Os outros $($down.Count) de $($ZABBIX_NODES.Count) nós estão em standby (só o nó ativo escuta); o agente troca sozinho se houver failover."
        }
    }
}

########################################
# Diagnóstico e reparo
########################################

function Get-ConfParam ([string] $key) {
    if (-not (Test-Path -LiteralPath $CONF_FILE)) { return '' }
    $re = "^\s*$([regex]::Escape($key))=(.*)$"
    foreach ($l in (Get-Content -LiteralPath $CONF_FILE)) {
        if ($l -match $re) { return $Matches[1].Trim() }
    }
    return ''
}

function Get-ConfEntidade {
    if ((Get-ConfParam 'HostMetadata') -match 'entidade=([a-z0-9-]+);') { return $Matches[1] }
    return ''
}

function Invoke-Troubleshoot {
    $script:problems = 0
    function Add-Problem ($m) { $script:problems++; Write-Host "[FALHA] $m" -ForegroundColor Red }

    Write-Host ''
    Write-Host "Nevolus Zabbix Installer $NZI_VERSION (Windows) - diagnóstico" -ForegroundColor White

    $installed = @(Get-InstalledAgent)
    $agent2  = $installed | Where-Object { $_.DisplayName -like '*2*' } | Select-Object -First 1
    $classic = $installed | Where-Object { $_.DisplayName -notlike '*2*' } | Select-Object -First 1

    if (-not $agent2) { Add-Problem 'Zabbix Agent2 não está instalado.' }
    elseif ($agent2.DisplayVersion -notlike "$ZABBIX_RELEASE*") { Add-Problem "Agent2 na versão $($agent2.DisplayVersion); esperada $ZABBIX_RELEASE. Use -Repair." }
    else { Write-Ok "Agent2 $($agent2.DisplayVersion)" }

    if ($classic) { Add-Problem "Agente clássico instalado ($($classic.DisplayName) $($classic.DisplayVersion)): disputa a porta $AGENT_PORT. Desinstale-o." }

    $svc = Get-Service -Name $SERVICE_NAME -ErrorAction SilentlyContinue
    if (-not $svc) { Add-Problem "Serviço '$SERVICE_NAME' não existe." }
    else {
        if ($svc.Status -ne 'Running') { Add-Problem "Serviço '$SERVICE_NAME' está $($svc.Status)." } else { Write-Ok 'Serviço em execução.' }
        if ($svc.StartType -ne 'Automatic') { Add-Problem "Serviço não inicia com o Windows (StartType $($svc.StartType))." }
    }

    if (Test-Path -LiteralPath $CONF_FILE) {
        $checks = [ordered]@{ Server = $ZABBIX_SERVER; ServerActive = $ZABBIX_SERVER_ACTIVE }
        foreach ($k in $checks.Keys) {
            $v = Get-ConfParam $k
            if ($v -ne $checks[$k]) { Add-Problem "$k = '$v'; esperado '$($checks[$k])'. Use -Repair." } else { Write-Ok "$k correto." }
        }
        $hn = Get-ConfParam 'Hostname'
        if (-not $hn) { Add-Problem 'Hostname vazio no arquivo de configuração.' } else { Write-Field 'Hostname' $hn }
        $meta = Get-ConfParam 'HostMetadata'
        Write-Field 'HostMetadata' ($(if ($meta) { $meta } else { '<vazio>' }))
        if ($meta -notmatch '^nzi so=windows') { Add-Problem 'HostMetadata fora do padrão do NZI: o autorregistro não reconhece o host. Use -Repair.' }
        elseif (-not (Get-ConfEntidade)) { Write-Warn2 'Sem código do cliente: o host fica em "Aguardando cliente".' }
    } else {
        Add-Problem "Arquivo de configuração não encontrado: $CONF_FILE"
    }

    $listen = Get-NetTCPConnection -LocalPort $AGENT_PORT -State Listen -ErrorAction SilentlyContinue
    if (-not $listen) { Add-Problem "Nada escutando na porta $AGENT_PORT." } else { Write-Ok "Porta $AGENT_PORT escutando." }

    $rule = Get-NetFirewallRule -DisplayName $FIREWALL_RULE -ErrorAction SilentlyContinue
    if (-not $rule) { Add-Problem "Regra de firewall '$FIREWALL_RULE' não existe. Use -Repair." }
    else {
        $addr = @(($rule | Get-NetFirewallAddressFilter).RemoteAddress)
        if ($addr -contains 'Any') { Add-Problem "Regra '$FIREWALL_RULE' libera a $AGENT_PORT para qualquer origem." }
        else { Write-Ok "Firewall: $AGENT_PORT liberada para $($addr -join ', ')" }
    }

    $before = $script:problems
    Test-Connectivity
    if ($script:noActive) { Add-Problem "Nenhum servidor Zabbix respondeu na $ACTIVE_PORT." }

    $log = Join-Path $INSTALL_DIR 'zabbix_agent2.log'
    if (Test-Path -LiteralPath $log) {
        $err = Get-Content -LiteralPath $log -Tail 300 | Select-String -Pattern 'fail|error|cannot|denied|rejected' | Select-Object -Last 5
        if ($err) { Write-Info 'Últimos erros no log do agente:'; $err | ForEach-Object { Write-Host "  $($_.Line)" } }
    }

    Write-Host ''
    if ($script:problems -eq 0) { Write-Ok 'Nenhum problema encontrado.'; return 0 }
    Write-Host "[FALHA] $($script:problems) problema(s) encontrado(s)." -ForegroundColor Red
    return 1
}

########################################
# Execução
########################################

if ($Troubleshoot -and ($Repair -or $DryRun)) { Stop-Nzi '-Troubleshoot não pode ser usado com -Repair ou -DryRun.' }
if ($Troubleshoot) { exit (Invoke-Troubleshoot) }

if ($Repair) {
    # Mantém o cadastro no Zabbix: Hostname e código do cliente atuais, salvo se informados.
    if (-not $HostName) { $HostName = Get-ConfParam 'Hostname' }
    if (-not $Entidade) { $Entidade = Get-ConfEntidade }
}

if (-not $HostName) { $HostName = Get-DefaultHostName }
$script:HostName = $HostName
Test-Inputs

$installed = @(Get-InstalledAgent)
$classic   = $installed | Where-Object { $_.DisplayName -notlike '*2*' }
$agent2    = $installed | Where-Object { $_.DisplayName -like '*2*' }

Write-Host ''
Write-Host "Nevolus Zabbix Installer $NZI_VERSION (Windows)" -ForegroundColor White
Write-Field 'Hostname'      $script:HostName
Write-Field 'Entidade'      ($(if ($Entidade) { $Entidade } else { '<nenhuma: vai para Aguardando cliente>' }))
Write-Field 'HostMetadata'  (Get-HostMetadata)
Write-Field 'Server'        $ZABBIX_SERVER
Write-Field 'ServerActive'  $ZABBIX_SERVER_ACTIVE
Write-Field 'Agent2'        "$ZABBIX_RELEASE (instalado: $(if ($agent2) { $agent2.DisplayVersion } else { 'nenhum' }))"
Write-Field 'PSK'           ($(if ($PskFile) { "sim (identidade $PskIdentity)" } else { 'não' }))
Write-Host ''

if ($classic) {
    Stop-Nzi "Existe o agente clássico instalado ($($classic.DisplayName) $($classic.DisplayVersion)). Desinstale-o antes: os dois usam a porta $AGENT_PORT."
}

if ($DryRun) {
    Write-Warn2 'Dry-run: nada foi alterado.'
    Test-Connectivity
    exit 0
}

if ($agent2 -and $agent2.DisplayVersion -like "$ZABBIX_RELEASE*" -and -not $Force) {
    Write-Info 'Agent2 já está nesta versão: só a configuração será reaplicada (use -Force para reinstalar).'
} else {
    Install-Agent
}
Set-AgentConfig
Set-Firewall
Test-Service

if ($Repair) {
    Write-Info 'Reparo aplicado. Conferindo...'
    exit (Invoke-Troubleshoot)
}

Test-Connectivity

Write-Host ''
Write-Ok "Pronto. Em 1 a 2 minutos o host $($script:HostName) aparece no Zabbix."
if (-not $Entidade) { Write-Warn2 'Sem -Entidade: o host vai para o grupo "Aguardando cliente".' }
