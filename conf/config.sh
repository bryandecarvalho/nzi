#!/usr/bin/env bash

###############################################################################
#
# Nevolus Zabbix Installer (NZI)
#
# Autor....: Bryan Carvalho
# Empresa..: Nevolus
#
###############################################################################

########################################
# Informações do Script
########################################

readonly SCRIPT_NAME="Nevolus Zabbix Installer"
readonly SCRIPT_VERSION="1.7.1"

readonly SCRIPT_AUTHOR="Bryan Carvalho"
readonly SCRIPT_COMPANY="Nevolus"

readonly SCRIPT_DOMAIN="monitoramento.centralserver.com.br"

########################################
# Configuração do Zabbix
########################################

#
# Versão padrão do Zabbix (EL8+, Ubuntu e Debian)
#

readonly DEFAULT_ZABBIX_VERSION="7.4"

#
# Será definida automaticamente pelo instalador
#

ZABBIX_VERSION=""

########################################
# Nós do cluster Zabbix (HA)
########################################

#
# Lista ÚNICA de servidores Zabbix (DC1 + DC2).
#
# Para incluir ou remover um nó, altere somente esta lista.
# Usamos IPs de propósito: os nomes node01/node02 resolvem apenas
# para o DC1 e deixariam o DC2 de fora.
#

readonly ZABBIX_NODES=(
    "177.101.144.42"    # DC1 - zabbixweb-node1
    "177.101.144.43"    # DC1 - zabbixweb-node2
    "177.101.156.68"    # DC2 - dc2-zabbixweb-node1
    "177.101.156.69"    # DC2 - dc2-zabbixweb-node2
)

#
# Server       -> checks passivos. Lista separada por VÍRGULA.
# ServerActive -> checks ativos. Nós de um MESMO cluster HA são separados
#                 por PONTO E VÍRGULA (com vírgula, o agente trataria cada
#                 nó como um servidor independente e enviaria dados em dobro).
#

ZABBIX_SERVER="$(IFS=','; echo "${ZABBIX_NODES[*]}")"
ZABBIX_SERVER_ACTIVE="$(IFS=';'; echo "${ZABBIX_NODES[*]}")"

readonly ZABBIX_SERVER ZABBIX_SERVER_ACTIVE

readonly ZABBIX_AGENT_PORT="10050"
readonly ZABBIX_ACTIVE_PORT="10051"

#
# yes -> libera a porta 10050 apenas para os nós acima
# no  -> libera a porta 10050 para qualquer origem (comportamento antigo)
#

readonly FIREWALL_RESTRICT_TO_NODES="yes"

#
# HostMetadata enviado no autorregistro (checks ativos).
# A action de autorregistro do Zabbix usa a condição "Host metadata contém nzi"
# para criar o host sozinho, já com template e grupo. Ver docs/AUTORREGISTRO.md.
#

readonly ZABBIX_HOST_METADATA="nzi so=linux"

#
# Código do cliente (--entidade=<código> ou pergunta no menu).
# Vai no HostMetadata como "entidade=<código>;" e a action "NZI - cliente <código>"
# (criada pelo NOC) põe o host no grupo do cliente. Vazio = "Aguardando cliente".
#

ENTIDADE=""
ENTIDADE_SET="no"

########################################
# Variáveis de Execução
########################################

OS=""
OS_VERSION=""
OS_MAJOR_VERSION=""
PACKAGE_MANAGER=""
INSTALL_MODE=""
HOSTNAME_ZABBIX=""

#
# Preenchidas por detect_agent (lib/configure.sh)
#

AGENT_SERVICE=""
AGENT_CONF=""
BACKUP_FILE=""

#
# Controle de modo de execução (install.sh)
#

MODE="install"
DRY_RUN="no"
ASSUME_YES="no"
HOSTNAME_ARG=""

#
# Toda execução é registrada aqui (além da tela)
#

readonly LOG_FILE="/var/log/nzi.log"
