#!/usr/bin/env bash

###############################################################################
#
# Nevolus Zabbix Installer (NZI)
#
# Autor....: Bryan Carvalho
# Empresa..: Nevolus
#
###############################################################################

set -euo pipefail

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

########################################
# Carrega Configuração
########################################

source "${BASE_DIR}/conf/config.sh"
source "${BASE_DIR}/conf/repos.sh"

########################################
# Carrega Bibliotecas
########################################

source "${BASE_DIR}/lib/colors.sh"
source "${BASE_DIR}/lib/functions.sh"
source "${BASE_DIR}/lib/banner.sh"
source "${BASE_DIR}/lib/menus.sh"
source "${BASE_DIR}/lib/installer.sh"
source "${BASE_DIR}/lib/plugins.sh"
source "${BASE_DIR}/lib/configure.sh"
source "${BASE_DIR}/lib/connectivity.sh"
source "${BASE_DIR}/lib/firewall.sh"
source "${BASE_DIR}/lib/service.sh"
source "${BASE_DIR}/lib/summary.sh"

########################################
# Ajuda
########################################

usage() {

    cat <<EOF
${SCRIPT_NAME} ${SCRIPT_VERSION}

Uso:
  sudo ./install.sh                          Instalação completa (interativa)
  sudo ./install.sh --yes [--hostname=NOME]  Instalação completa sem perguntas (uso em lote)
  sudo ./install.sh --reconfigure            Atualiza Server/ServerActive de um agente já instalado
  sudo ./install.sh --reconfigure --dry-run  Mostra o que seria alterado, sem alterar nada

Opções:
  --reconfigure   Reconfigura o agente existente (backup + reinício + reversão automática)
  --dry-run       Somente com --reconfigure: não altera nada
  -y, --yes       Instalação completa sem perguntas
  --hostname=X    Somente com --yes: Hostname do agente (padrão: hostname da máquina)
  -v, --version   Mostra a versão
  -h, --help      Mostra esta ajuda

Servidores Zabbix configurados (conf/config.sh):
  Server       = ${ZABBIX_SERVER}
  ServerActive = ${ZABBIX_SERVER_ACTIVE}
EOF

}

########################################
# Argumentos
########################################

parse_args() {

    local arg

    for arg in "$@"; do

        case "${arg}" in

            --reconfigure)
                MODE="reconfigure"
                ;;

            --dry-run)
                DRY_RUN="yes"
                ;;

            -y|--yes)
                ASSUME_YES="yes"
                ;;

            --hostname=*)
                HOSTNAME_ARG="${arg#*=}"
                ;;

            -v|--version)
                echo "${SCRIPT_NAME} ${SCRIPT_VERSION}"
                exit 0
                ;;

            -h|--help)
                usage
                exit 0
                ;;

            *)
                echo "Opção inválida: ${arg}" >&2
                echo >&2
                usage >&2
                exit 1
                ;;

        esac

    done

    if [[ "${DRY_RUN}" == "yes" && "${MODE}" != "reconfigure" ]]; then
        echo "--dry-run só pode ser usado junto com --reconfigure." >&2
        exit 1
    fi

    if [[ -n "${HOSTNAME_ARG}" && "${ASSUME_YES}" != "yes" ]]; then
        echo "--hostname só pode ser usado junto com --yes." >&2
        exit 1
    fi

}

########################################
# Programa Principal
########################################

main() {

    parse_args "$@"

    check_root

    # Tela e log ao mesmo tempo
    exec > >(tee -a "${LOG_FILE}") 2>&1
    echo "===== $(date '+%F %T') ${SCRIPT_NAME} ${SCRIPT_VERSION} $* ====="

    if [[ "${MODE}" == "reconfigure" ]]; then

        reconfigure_agent

        exit 0

    fi

    banner

    detect_os

    if [[ "${ASSUME_YES}" == "yes" ]]; then

        INSTALL_MODE="Completa"
        HOSTNAME_ZABBIX="${HOSTNAME_ARG:-$(hostnamectl --static 2>/dev/null || hostname)}"

    else

        echo
        read -rp "Continuar com ${OS} ${OS_VERSION}? (S/N): " RESP

        if [[ ! "${RESP^^}" =~ ^S$ ]]; then
            warning "Instalação cancelada pelo usuário."
            exit 0
        fi

        select_install_mode

        ask_hostname

        show_summary

        pause

    fi

    select_plugins

    select_zabbix_version

    ####################################
    # Instalação
    ####################################

    install_repository

    install_agent

    install_plugins

    configure_agent

    configure_firewall

    start_service

    check_connectivity

    ####################################
    # Finalização
    ####################################

    final_summary

}

main "$@"
