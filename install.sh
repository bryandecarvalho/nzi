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
source "${BASE_DIR}/lib/maintenance.sh"

########################################
# Ajuda
########################################

usage() {

    cat <<EOF
${SCRIPT_NAME} ${SCRIPT_VERSION}

Uso:
  sudo ./install.sh                          Instalação completa (interativa)
  sudo ./install.sh --yes --entidade=nck     Instalação completa sem perguntas, já com o código do cliente
  sudo ./install.sh --yes [--hostname=NOME]  Instalação completa sem perguntas (uso em lote)
  sudo ./install.sh --troubleshoot           Diagnostica o agente (não altera nada)
  sudo ./install.sh --repair                 Corrige versão errada, configuração, firewall e serviço
  sudo ./install.sh --reconfigure            Atualiza Server/ServerActive de um agente já instalado
  sudo ./install.sh --reconfigure --dry-run  Mostra o que seria alterado, sem alterar nada

Opções:
  --entidade=<código>  Código do cliente (cadastrado no NOC, em Autorregistro NZI).
                       O host entra sozinho no grupo do cliente. Sem código, vai
                       para "Aguardando cliente". Com --reconfigure, troca o código.
  --reconfigure        Reconfigura o agente existente (backup + reinício + reversão automática)
  --dry-run            Somente com --reconfigure: não altera nada
  --troubleshoot       Diagnóstico: versão, serviço, configuração, porta, rede e erros recentes
  --repair             Reparo: reinstala na versão certa e reaplica configuração (mantém o Hostname)
  -y, --yes            Instalação completa sem perguntas
  --hostname=X         Com --yes ou --repair: Hostname do agente (padrão: hostname da máquina)
  -v, --version        Mostra a versão
  -h, --help           Mostra esta ajuda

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

    while [[ $# -gt 0 ]]; do

        arg="$1"
        shift

        case "${arg}" in

            --entidade=*)
                ENTIDADE="${arg#*=}"
                ENTIDADE_SET="yes"
                ;;

            --entidade)
                ENTIDADE="${1:-}"
                ENTIDADE_SET="yes"
                shift || true
                ;;

            --reconfigure)
                MODE="reconfigure"
                ;;

            --troubleshoot)
                MODE="troubleshoot"
                ;;

            --repair)
                MODE="repair"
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

    if [[ -n "${HOSTNAME_ARG}" ]] && ! valid_hostname "${HOSTNAME_ARG}"; then
        echo "Hostname inválido: use só letras, números, ponto, espaço, _ e - (até 128)." >&2
        exit 1
    fi

    if [[ -n "${HOSTNAME_ARG}" && "${ASSUME_YES}" != "yes" && "${MODE}" != "repair" ]]; then
        echo "--hostname só pode ser usado junto com --yes ou --repair." >&2
        exit 1
    fi

    if [[ "${ENTIDADE_SET}" == "yes" ]]; then
        ENTIDADE="${ENTIDADE,,}"
        if ! valid_entidade "${ENTIDADE}"; then
            echo "Código de cliente inválido: '${ENTIDADE}'. Use de 2 a 32 caracteres: letras minúsculas, números e hífen (ex.: nck, oab-ba)." >&2
            exit 1
        fi
    fi

}

########################################
# Modos que não são instalação (só retornam se MODE=install)
########################################

run_maintenance_mode() {

    case "${MODE}" in
        reconfigure)  reconfigure_agent;  exit 0 ;;
        troubleshoot) troubleshoot_agent; exit $? ;;
        repair)       repair_agent;       exit $? ;;
    esac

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

    run_maintenance_mode

    banner

    detect_os

    if [[ "${ASSUME_YES}" == "yes" ]]; then

        INSTALL_MODE="Completa"
        HOSTNAME_ZABBIX="${HOSTNAME_ARG:-$(hostnamectl --static 2>/dev/null || hostname)}"

        echo
        print_field "Hostname" "${HOSTNAME_ZABBIX}"
        print_field "Cliente"  "${ENTIDADE:-(nenhum) -> grupo \"Aguardando cliente\"}"
        print_field "Modo"     "instalação completa, sem perguntas (--yes)"

    else

        echo
        read -rp "Continuar com ${OS} ${OS_VERSION}? (S/N): " RESP

        if [[ ! "${RESP^^}" =~ ^S$ ]]; then
            warning "Instalação cancelada pelo usuário."
            exit 0
        fi

        select_install_mode

        run_maintenance_mode

        ask_hostname

        if [[ "${ENTIDADE_SET}" != "yes" ]]; then
            ask_entidade
        fi

        show_summary

        pause

    fi

    select_plugins

    select_zabbix_version

    ####################################
    # Instalação
    ####################################

    STEP_TOTAL=7

    step "Repositório oficial do Zabbix ${ZABBIX_VERSION}"
    install_repository

    step "Zabbix Agent2"
    install_agent

    step "Plugins"
    install_plugins

    step "Configuração (Server, ServerActive, Hostname, HostMetadata)"
    configure_agent

    step "Firewall (porta ${ZABBIX_AGENT_PORT} só para os servidores Zabbix)"
    configure_firewall

    step "Serviço"
    start_service

    step "Conexão com os servidores Zabbix"
    check_connectivity

    ####################################
    # Finalização
    ####################################

    final_summary

}

main "$@"
