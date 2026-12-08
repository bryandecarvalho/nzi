# Testes das funções do windows/install.ps1 (sem executar a instalação).
# Roda no Windows (PowerShell 5.1) e no Linux (pwsh, usado pelo CI).
#   pwsh -File tests/windows_tests.ps1 [-Online]
param([switch] $Online)

$f = Join-Path $PSScriptRoot '..\windows\install.ps1'
$t = $null; $e = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $f), [ref]$t, [ref]$e)
if ($e) { $e | ForEach-Object { "ERRO sintaxe $($_.Extent.StartLineNumber): $($_.Message)" }; exit 1 }

# Carrega só as funções (o script em si exige administrador)
$ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) |
    ForEach-Object { Invoke-Expression $_.Extent.Text }
function Stop-Nzi($m) { throw $m }   # no script chama exit

$pass = 0; $fail = 0
function Check($name, $cond) { if ($cond) { $script:pass++ } else { $script:fail++; "  FAIL  $name" } }

# Set-ConfParam
$conf = @('# Server=127.0.0.1', 'Server=127.0.0.1', 'ServerActive=127.0.0.1', 'Hostname=Windows host', 'Hostname=dup')
$r = Set-ConfParam $conf 'Server' 'a,b'
Check 'substitui Server' (($r -contains 'Server=a,b') -and -not ($r -contains 'Server=127.0.0.1'))
Check 'mantem comentario' ($r -contains '# Server=127.0.0.1')
$r = Set-ConfParam $r 'Hostname' 'srv01'
Check 'Hostname duplicado vira um so' ((@($r | Where-Object { $_ -like 'Hostname=*' })).Count -eq 1 -and ($r -contains 'Hostname=srv01'))
$r = Set-ConfParam $r 'HostMetadata' 'nzi so=windows'
Check 'acrescenta quando nao existe' ($r[-1] -eq 'HostMetadata=nzi so=windows')
Check 'arquivo de 1 linha continua lista' ((Set-ConfParam @('A=1') 'B' '2').Count -eq 2)

# Metadata
$Entidade = ''; Check 'metadata sem entidade' ((Get-HostMetadata) -eq 'nzi so=windows')
$Entidade = 'nck'; Check 'metadata com entidade e ;' ((Get-HostMetadata) -eq 'nzi so=windows entidade=nck;')

# Leitura do arquivo (usada por -Troubleshoot e -Repair)
$CONF_FILE = Join-Path ([IO.Path]::GetTempPath()) "nzi-test-$PID.conf"
Set-Content $CONF_FILE @('# Hostname=comentado', 'Hostname=srv-atual', 'HostMetadata=nzi so=windows entidade=oab-ba;')
Check 'Get-ConfParam ignora comentario' ((Get-ConfParam 'Hostname') -eq 'srv-atual')
Check 'Get-ConfEntidade le o codigo' ((Get-ConfEntidade) -eq 'oab-ba')
Check 'Get-ConfParam vazio se nao existe' ((Get-ConfParam 'TLSConnect') -eq '')
Set-Content $CONF_FILE 'HostMetadata=nzi so=windows'
Check 'Get-ConfEntidade vazio sem codigo' ((Get-ConfEntidade) -eq '')
Remove-Item $CONF_FILE
Check 'Get-ConfParam sem arquivo' ((Get-ConfParam 'Hostname') -eq '')

# Validações
$PskIdentity = ''; $PskFile = ''
$script:HostName = 'srv01.cliente.com.br'
$Entidade = 'nck';   Check 'entidade valida'   ($(try { Test-Inputs; $true } catch { $false }))
$Entidade = 'NCK X'; Check 'entidade invalida' ($(try { Test-Inputs; $false } catch { $true }))
$Entidade = 'nck'; $script:HostName = 'srv;rm'; Check 'hostname invalido' ($(try { Test-Inputs; $false } catch { $true }))
$script:HostName = 'srv01'; $PskIdentity = 'x'; Check 'PSK sem arquivo' ($(try { Test-Inputs; $false } catch { $true }))
$tmp = Join-Path ([IO.Path]::GetTempPath()) "nzi-psk-$PID"
Set-Content $tmp ('ab' * 16); $PskFile = $tmp
Check 'PSK valida' ($(try { Test-Inputs; $true } catch { $false }))
Set-Content $tmp 'zz'; Check 'PSK invalida' ($(try { Test-Inputs; $false } catch { $true }))
Remove-Item $tmp

if ($Online) {
    $ZABBIX_VERSION = '7.4'; $ZABBIX_RELEASE = '7.4.16'
    $url = Get-MsiUrl
    try { $h = Invoke-WebRequest -Uri $url -Method Head -UseBasicParsing; Check "MSI existe no CDN" ($h.StatusCode -eq 200) } catch { Check "MSI existe no CDN: $url" $false }
}

"PASS=$pass FAIL=$fail"
if ($fail) { exit 1 }
