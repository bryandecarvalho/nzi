# Changelog

## [1.7.1]

### Interface
- Teste de conexão: com pelo menos um nó respondendo na 10051, mostra só `Conexão OK: nó ativo <IP>` e uma linha dizendo que os demais estão em standby (antes cada nó em standby aparecia como "sem resposta"). Os nós só são listados um a um quando nenhum responde. Vale para Linux e Windows.
- Resumo final: "Servidores" passa a mostrar o nó ativo.

## [1.7.0]

### Interface
- Etapas numeradas (`[3/7] Plugins`) e banner compacto com a versão certa (antes fixo em "v1.0.0").
- Saída do dnf/apt/rpm vai só para `/var/log/nzi.log`; se um comando falhar, a tela mostra as últimas 15 linhas.
- Resumo final com o resultado (concluída / sem conexão / serviço inativo) e próximos passos conforme o caso
  (grupo do cliente ou "Aguardando cliente", porta 10051 de saída, `--troubleshoot`, `--repair`).
- No `--yes` mostra Hostname, Cliente e Modo antes de começar e não limpa a tela; sem cor fora de terminal ou com `NO_COLOR`.

### Corrigido
- Linhas separadoras saíam como `�` em terminal UTF-8 (`tr` cortava o `═` ao meio).
- Mensagem de sucesso com espaço duplicado ("Instalação  com sucesso").

## [1.6.0]

### Adicionado
- Release no GitHub a cada tag `vX.Y.Z` (`.github/workflows/release.yml`): `nzi.tar.gz`, `nzi.zip` e `SHA256SUMS`.
  Instalação sem git: `curl -fsSL .../releases/latest/download/nzi.tar.gz | tar xz && bash nzi/install.sh --yes --entidade=<código>`.
- Windows: `-Troubleshoot` (diagnóstico, sai com 1 se achar problema) e `-Repair` (versão, configuração, firewall e
  serviço, mantendo Hostname e código do cliente).
- `tests/windows_tests.ps1`: testes das funções do instalador Windows, também no CI (pwsh).

## [1.5.1]

Traz para a `main` as correções 1.4.1 e 1.4.2 (abaixo), feitas em paralelo à 1.5.0.
README: instalação em uma linha já com `--entidade`.

## [1.5.0]

### Adicionado
- `--entidade=<código>`: código do cliente no `HostMetadata` (`nzi so=linux entidade=<código>;`). Com ele o
  autorregistro do Zabbix coloca o host no grupo do cliente; sem ele, o host vai para "Aguardando cliente".
  Funciona com `--yes`, no menu interativo e no `--reconfigure` (que troca o código ou mantém o atual).
- `--repair` mantém o código do cliente já configurado.
- Instalador Windows (`windows/install.ps1`): MSI oficial do Agent2 7.4.16 com assinatura conferida,
  `HostMetadata` com `so=windows`, firewall da 10050 só para os servidores Zabbix, `-DryRun` e `-Force`.
- `docs/AUTORREGISTRO.md`: ações de autorregistro (Linux, Windows e reserva sem código).

## [1.4.2]

### Corrigido
- `--troubleshoot` dizia "Nenhum problema" mesmo sem nenhum servidor Zabbix alcançável na 10051: agora conta como problema.
- Dica de conectividade falava em liberar a 10050; o que falta nesse caso é a saída para os nós na 10051 (com comando `nc` de teste).
- Separadores apareciam como `▒` em terminal sem UTF-8: usa `=`/`-` nesse caso.
- README: instalação automática em uma linha (`git clone ... && bash nzi/install.sh --yes`).

## [1.4.1]

### Segurança
- Hostname validado (letras, números, `.`, espaço, `_`, `-`): antes `|`, `&` ou quebra de linha
  quebravam o arquivo ou injetavam linhas nele (ex.: `AllowKey=system.run[*]`).
- Aviso, na instalação e no `--troubleshoot`, quando a porta 10050 está aberta para qualquer origem.
- README: seção Segurança.

### Corrigido
- `install.sh` não vinha executável no clone (`sudo ./install.sh: command not found`): gravado com modo 755 no git.

## [1.4.0]

### Adicionado
- `--troubleshoot`: diagnóstico sem alterar nada (versão instalada x esperada, agente clássico, serviço,
  Server/ServerActive, Hostname, `zabbix_agent2 -T`, porta 10050, rede e erros do journal). Sai com 1 se achar problema.
- `--repair`: troca o Agent2 de versão errada pela certa (com backup da configuração), reinstala se a versão
  estiver certa, reaplica repositório, plugins, configuração, firewall e serviço, mantendo o Hostname. Aceita `--hostname=`.
- Menu: opções Diagnóstico e Reparar no lugar de "Ferramentas (em breve)".

### Corrigido
- RPM com `zabbix-release` de outra versão (ex.: 6.0) não era trocado.

## [1.3.0]

### Adicionado
- `--yes` e `--hostname=NOME`: instalação completa sem perguntas, para uso em lote.
- Log de toda execução em `/var/log/nzi.log`.
- CI no GitHub Actions: shellcheck, testes locais e instalação real em contêineres (`tests/e2e.sh`).
- README atualizado.

## [1.2.0]

### Adicionado
- Debian 13 e Ubuntu 26.04 (Zabbix 7.4).
- Aviso quando `Server`/`ServerActive` também aparece em `zabbix_agent*.d/*.conf`.
- `--reconfigure` agora também libera o firewall para todos os nós (DC1 + DC2).

### Corrigido
- Plugins nunca eram instalados (`select_plugins` não era chamado); pacotes inexistentes (mysql/docker, embutidos no Agent2) removidos; plugin indisponível não aborta mais.
- Reexecução falhava em RPM com `zabbix-release` já instalado.
- Instalação configurava o `zabbix_agentd.conf` quando o agente clássico estava rodando; agora o clássico é parado/desativado (conflito na porta 10050).
- UFW com regra antiga só do DC1 impedia a liberação dos nós do DC2.
- `.deb` baixado em caminho fixo do `/tmp`; agora usa `mktemp`. `apt` trocado por `apt-get`.

## [1.1.0]

### Adicionado
- Lista única de servidores Zabbix (`ZABBIX_NODES`) com DC1 e DC2 em `conf/config.sh`.
- `Server` (vírgula) e `ServerActive` (ponto e vírgula, formato de cluster HA) gerados a partir da lista.
- Modo `--reconfigure` para atualizar um agente já instalado, com backup, reinício e reversão automática.
- Modo `--dry-run` (com `--reconfigure`) para ver as alterações sem aplicá-las.
- Detecção automática do Agent2 ou do Agent clássico (`zabbix_agent2.conf`, `zabbix_agentd.conf`).
- Teste de conectividade com os servidores Zabbix ao final da instalação/reconfiguração (`lib/connectivity.sh`).
- Opções `--help` e `--version`.

### Alterado
- `ZABBIX_SERVER` deixou de usar `node01/node02.centralserver.com.br` (resolvem só para o DC1) e passou a usar IPs.
- `ServerActive` deixou de usar vírgula; nós do mesmo cluster HA agora são separados por `;`.
- O `Hostname` gravado no agente passa a ser o escolhido no menu (antes era ignorado e usava `hostname -f`).
- Parâmetros do agente agora são atualizados, descomentados ou acrescentados (antes, se a linha não existisse, nada era gravado).
- Firewall: a porta 10050/tcp é liberada apenas para os servidores Zabbix (`FIREWALL_RESTRICT_TO_NODES`). Se a porta já estiver aberta para todos, ela é mantida.
- Backups preservam dono, permissões e data (`cp -p`).

## [1.0.0]

- Primeira versão do Nevolus Zabbix Installer.
