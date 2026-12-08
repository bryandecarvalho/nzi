# NZI - Nevolus Zabbix Installer

Script Bash que instala e configura o Zabbix Agent2 (repositório oficial, plugins, firewall, serviço)
em servidores Linux de clientes da Nevolus, apontando para o cluster Zabbix HA (DC1 + DC2).
Não é site: não tem servidor de publicação, o GitHub é o destino final.

Stack: Bash 4+ (`set -euo pipefail`), sem dependências além de curl/systemd. Zabbix 7.4 (6.0 LTS em EL7).

## Pastas
- `install.sh`: argumentos (`--yes`, `--hostname=`, `--reconfigure`, `--dry-run`, `--troubleshoot`, `--repair`) e fluxo principal
- `conf/config.sh`: versão do script, **`ZABBIX_NODES`** (lista única de IPs dos nós), portas, `LOG_FILE`
- `conf/repos.sh`: URL do `zabbix-release` por `distro:versão` (conferir com `curl -I` antes de incluir)
- `lib/`: um módulo por etapa (installer, plugins, configure, firewall, service, connectivity, menus);
  `maintenance.sh` = diagnóstico (só lê) e reparo (reusa as etapas da instalação)
- `tests/run_tests.sh`: testes locais com `systemctl` simulado (não toca em servidor)
- `tests/e2e.sh` + `.github/workflows/ci.yml`: instalação real em contêineres no CI

## Comandos
```bash
bash tests/run_tests.sh                 # testes locais (só resumo + falhas)
sudo ./install.sh                       # instalação interativa
sudo ./install.sh --yes --hostname=X    # instalação sem perguntas
sudo ./install.sh --reconfigure [--dry-run]
sudo ./install.sh --troubleshoot | --repair
```
Publicar (sem perguntar): terminou a correção e os testes passaram → registrar no `CHANGELOG.md`
(e README/CLAUDE.md se mudar uso ou comandos), commit, `git push origin <branch>` e PR para `main`
(`gh pr create`). O CI precisa ficar verde; o merge é feito quando o Bryan pedir. Versão: `conf/config.sh` (`SCRIPT_VERSION`) + `VERSION` + `CHANGELOG.md` + teste `--version`.
Rollback: `git revert` do merge na `main`. No servidor, `--reconfigure` faz backup (`<conf>.bak.<data>`)
e reverte sozinho se o agente não subir.

## Contrato com o NevolusNOC (autorregistro, NOC 0.7.0)
- `HostMetadata=nzi linux entidade=<código>;` (o `;` é obrigatório). Código: `^[a-z0-9][a-z0-9-]{1,31}$` (= `NziCode::FORMAT`).
- Mudou o formato aqui → mudar no NOC (`app/Services/Nzi/NziAutoregService.php`) e vice-versa.

## Regras
- Código, mensagens e commits em português.
- `ServerActive` separado por **ponto e vírgula** (nós do mesmo cluster HA); `Server` por vírgula.
- Nunca nomes `node01/node02` (resolvem só para o DC1): usar IPs.
- Plugins com pacote próprio: só PostgreSQL, MongoDB e MSSQL (MySQL e Docker são embutidos no Agent2).
- Scripts commitados do Windows: `git update-index --chmod=+x <arquivo>` (senão chegam sem permissão de execução).
- Lógica nova leva teste em `tests/run_tests.sh`. O CI não cobre systemd/firewall: validar numa VM.

## Pendências
- Repositório público com os IPs dos nós em `conf/config.sh` (avaliar deixar privado).
- Migrar para Zabbix LTS (8.0 já existe) depende da versão dos servidores.
