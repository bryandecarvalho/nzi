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

## Distribuição (desde 08/12/2026)
- Release: tag `vX.Y.Z` → `.github/workflows/release.yml` publica `nzi.tar.gz`, `nzi.zip`, `SHA256SUMS`.
- Espelho público: `https://monitoramento.centralserver.com.br/nzi/` nos 4 nós web (.144.42/.43, .156.68/.69):
  `/usr/local/bin/nzi-mirror` + `/etc/cron.d/nzi-mirror` (min 23 de cada hora, confere SHA256) → `/var/www/nzi`;
  Apache `/etc/httpd/conf.d/nzi.conf` (Alias, só estáticos). Log: `/var/log/nzi-mirror.log`.
- HAProxy (.144.41, .144.46, .156.74, .156.75): `acl nzi_pkg` no `frontend myfrontend` libera só
  `/nzi/(nzi.tar.gz|nzi.zip|SHA256SUMS|VERSION)` com GET/HEAD fora da VPN. Backup `haproxy.cfg.bak-<data>-nzi`.
  Qualquer outro arquivo novo no espelho precisa entrar nessa regex.
- Para publicar: SCRIPT_VERSION, VERSION (sem "v"), CHANGELOG e histórico do README na mesma versão; depois da
  release, rodar `nzi-mirror` nos 4 web para não esperar o cron. Atualizar junto o guia .docx da equipe se a tela mudar.
- HA: só o nó ativo escuta a 10051; os demais em standby não respondem e isso é normal. `check_connectivity` (e o
  `Test-Connectivity` do Windows) mostra só o nó ativo e lista os nós um a um apenas quando nenhum responde (v1.7.1).
- O NOC (Administração → Autorregistro NZI) gera a linha de instalação com essa URL (`NziAutoregService::PACKAGE_URL`).

## Autorregistro (Zabbix)
- `HostMetadata=nzi so=linux|windows [entidade=<código>;]`. Actions: "NZI - Linux/Windows (template)" pelo `so=`,
  "NZI - cliente <código>" (gerenciadas pelo NOC) e "NZI - reserva (sem código válido)" → "Aguardando cliente"
  (o NOC mantém nela um "não contém" para cada código cadastrado). Não mudar o formato sem mudar as actions.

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
