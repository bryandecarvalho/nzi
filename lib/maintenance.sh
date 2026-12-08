#!/usr/bin/env bash

########################################
# Diagnóstico (--troubleshoot) e Reparo (--repair)
########################################

readonly AGENT2_CONF="/etc/zabbix/zabbix_agent2.conf"

#
# Versão "maior.menor" do Agent2 instalado (ex.: 7.4). Vazio se não instalado.
#

agent2_version() {

    command -v zabbix_agent2 &>/dev/null || return 0

    zabbix_agent2 -V 2>/dev/null | head -n 1 | grep -oE '[0-9]+\.[0-9]+' | head -n 1 || true

}

########################################
# Diagnóstico: só lê, nunca altera.
# Retorna 0 se está tudo certo, 1 se encontrou problema.
########################################

troubleshoot_agent() {

    local problems=0 ver errs
    local listen_pat=":${ZABBIX_AGENT_PORT}[[:space:]]"

    title "Diagnóstico do Zabbix Agent2"

    detect_os
    select_zabbix_version

    _ok()  { success "$1"; }
    _bad() { echo -e "${RED}[FALHA]${RESET} $1"; problems=$((problems + 1)); }

    # 1. Instalação e versão
    ver="$(agent2_version)"

    if [[ -z "${ver}" ]]; then
        _bad "Zabbix Agent2 não está instalado."
    elif [[ "${ver}" != "${ZABBIX_VERSION}" ]]; then
        _bad "Agent2 ${ver} instalado; o esperado para ${OS} ${OS_VERSION} é ${ZABBIX_VERSION}."
    else
        _ok "Agent2 ${ver} instalado (versão esperada)."
    fi

    # 2. Agente clássico disputando a porta
    if systemctl is-active --quiet zabbix-agent 2>/dev/null; then
        _bad "Zabbix Agent clássico está rodando (disputa a porta ${ZABBIX_AGENT_PORT} com o Agent2)."
    fi

    # 3. Serviço
    if systemctl is-active --quiet zabbix-agent2 2>/dev/null; then
        _ok "Serviço zabbix-agent2 em execução."
    else
        _bad "Serviço zabbix-agent2 parado."
    fi

    if systemctl is-enabled --quiet zabbix-agent2 2>/dev/null; then
        _ok "Serviço habilitado na inicialização."
    else
        _bad "Serviço não está habilitado na inicialização."
    fi

    # 4. Configuração
    AGENT_CONF="${NZI_CONF:-${AGENT2_CONF}}"

    if [[ ! -f "${AGENT_CONF}" ]]; then

        _bad "Arquivo ${AGENT_CONF} não encontrado."

    else

        if verify_conf; then
            _ok "Server/ServerActive apontam para os servidores atuais (DC1 + DC2)."
        else
            _bad "Server/ServerActive diferentes do esperado (atual: $(get_conf_param Server "${AGENT_CONF}"))."
        fi

        if [[ -n "$(get_conf_param Hostname "${AGENT_CONF}")" ]]; then
            _ok "Hostname: $(get_conf_param Hostname "${AGENT_CONF}")"
        else
            _bad "Hostname não definido."
        fi

        if [[ -n "$(get_entidade "${AGENT_CONF}")" ]]; then
            _ok "Entidade: $(get_entidade "${AGENT_CONF}")"
        else
            warning "Sem entidade no HostMetadata: o host fica em \"Aguardando cliente\". Corrija com --repair --entidade=<código>."
        fi

        check_includes

        if [[ -n "${ver}" ]]; then
            if zabbix_agent2 -T -c "${AGENT_CONF}" &>/dev/null; then
                _ok "Arquivo de configuração válido (zabbix_agent2 -T)."
            else
                _bad "Arquivo de configuração inválido: rode 'zabbix_agent2 -T -c ${AGENT_CONF}'."
            fi
        fi

    fi

    # 5. Porta
    if ss -ltn 2>/dev/null | grep -qE "${listen_pat}"; then
        _ok "Porta ${ZABBIX_AGENT_PORT}/TCP escutando."
    else
        _bad "Nada escutando na porta ${ZABBIX_AGENT_PORT}/TCP."
    fi

    if port_open_to_all; then
        warning "${OPEN_TO_ALL_MSG}"
    fi

    # 6. Rede até os servidores (informativo)
    check_connectivity

    if (( NZI_REACHABLE == 0 )); then
        _bad "Nenhum servidor Zabbix alcançável na porta ${ZABBIX_ACTIVE_PORT} (checks ativos não chegam)."
    fi

    # 7. Erros recentes
    errs="$(journalctl -u zabbix-agent2 -p err -n 5 --no-pager -q 2>/dev/null || true)"

    if [[ -n "${errs}" ]]; then
        warning "Últimos erros no journal:"
        echo "${errs}"
    fi

    echo

    if (( problems == 0 )); then
        success "Nenhum problema encontrado."
        return 0
    fi

    warning "${problems} problema(s) encontrado(s). Para corrigir: sudo ./install.sh --repair"
    return 1

}

########################################
# Reparo: deixa o agente igual a uma instalação nova,
# mantendo o Hostname já configurado.
########################################

repair_agent() {

    local ver f

    title "Reparo do Zabbix Agent2"

    detect_os
    select_zabbix_version

    # Hostname atual (Agent2 ou clássico) para não perder o cadastro no Zabbix
    HOSTNAME_ZABBIX=""

    for f in "${AGENT2_CONF}" /etc/zabbix/zabbix_agentd.conf /etc/zabbix_agentd.conf; do
        HOSTNAME_ZABBIX="$(get_conf_param Hostname "${f}")"
        [[ -n "${HOSTNAME_ZABBIX}" ]] && break
    done

    HOSTNAME_ZABBIX="${HOSTNAME_ARG:-${HOSTNAME_ZABBIX:-$(hostnamectl --static 2>/dev/null || hostname)}}"

    info "Hostname mantido: ${HOSTNAME_ZABBIX}"

    # Entidade: a do argumento ou a que já estava no agente
    ENTIDADE="${ENTIDADE_ARG:-$(get_entidade "${AGENT2_CONF}")}"

    # Versão diferente da esperada: remove e instala a certa
    ver="$(agent2_version)"

    if [[ -n "${ver}" && "${ver}" != "${ZABBIX_VERSION}" ]]; then

        warning "Agent2 ${ver} instalado; será trocado pela versão ${ZABBIX_VERSION}."

        cp -p "${AGENT2_CONF}" "${AGENT2_CONF}.bak.$(date +%F_%H%M%S)" 2>/dev/null \
            && info "Backup da configuração antiga: ${AGENT2_CONF}.bak.* (UserParameters personalizados ficam lá)"

        systemctl stop zabbix-agent2 2>/dev/null || true

        case "${PACKAGE_MANAGER}" in
            apt) apt-get remove -y zabbix-agent2 ;;
            *)   "${PACKAGE_MANAGER}" remove -y zabbix-agent2 ;;
        esac

    elif [[ -n "${ver}" ]]; then

        # Mesma versão, mas pode estar com arquivos danificados
        info "Reinstalando o Agent2 ${ver}..."

        case "${PACKAGE_MANAGER}" in
            apt) apt-get install --reinstall -y zabbix-agent2 ;;
            *)   "${PACKAGE_MANAGER}" reinstall -y zabbix-agent2 ;;
        esac

    fi

    install_repository

    install_agent

    INSTALL_MODE="Completa"
    select_plugins
    install_plugins

    configure_agent

    configure_firewall

    start_service

    echo

    troubleshoot_agent

}
