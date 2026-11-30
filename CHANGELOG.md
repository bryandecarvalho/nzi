# Changelog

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
