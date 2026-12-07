#!/usr/bin/env bash
# Instalação real dentro de um contêiner (sem systemd): repositório, Agent2,
# plugins e configuração. Usado pelo CI; serviço e firewall ficam de fora.
set -euo pipefail
R="$(cd "$(dirname "$0")/.." && pwd)"

if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq && apt-get install -y -qq curl >/dev/null
fi

source "$R/conf/config.sh"; source "$R/conf/repos.sh"
for f in colors functions menus installer plugins configure maintenance; do source "$R/lib/$f.sh"; done

detect_os
select_zabbix_version
install_repository
install_agent
INSTALL_MODE="Completa"; select_plugins; install_plugins
HOSTNAME_ZABBIX="e2e-teste"; configure_agent

conf=/etc/zabbix/zabbix_agent2.conf
grep -qx "Server=${ZABBIX_SERVER}" "$conf"
grep -qx "ServerActive=${ZABBIX_SERVER_ACTIVE}" "$conf"
grep -qx "Hostname=e2e-teste" "$conf"
mkdir -p /run/zabbix   # no servidor o systemd cria; no contêiner não
zabbix_agent2 -T -c "$conf" >/dev/null   # o próprio agente valida o arquivo
[[ "$(agent2_version)" == "${ZABBIX_VERSION}" ]]   # detecção de versão usada no --troubleshoot/--repair
echo "E2E OK: ${OS} ${OS_VERSION}"
