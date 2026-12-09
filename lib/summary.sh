#!/usr/bin/env bash

########################################
# Resumo Final
########################################

final_summary() {

    local ok=yes svc="ativo" reach="${NZI_REACHABLE:-0}" total="${#ZABBIX_NODES[@]}"

    if ! systemctl is-active --quiet zabbix-agent2; then
        svc="INATIVO"
        ok=no
    fi

    echo
    separator

    if [[ "${ok}" == "yes" && "${reach}" -gt 0 ]]; then
        echo -e "  ${GREEN}✔ Instalação concluída${RESET}"
    elif [[ "${ok}" == "yes" ]]; then
        echo -e "  ${YELLOW}! Instalação concluída, mas sem conexão com o Zabbix${RESET}"
    else
        echo -e "  ${RED}✖ Instalação concluída, mas o serviço não está ativo${RESET}"
    fi

    separator
    echo

    print_field "Hostname"  "${HOSTNAME_ZABBIX}"
    print_field "Cliente"   "${ENTIDADE:-(nenhum) -> grupo \"Aguardando cliente\"}"
    print_field "Sistema"   "${OS} ${OS_VERSION}"
    print_field "Agent2"    "Zabbix ${ZABBIX_VERSION}, serviço ${svc}"
    if (( reach > 0 )); then
        print_field "Servidores" "conectado ao nó ativo ${NZI_ACTIVE_NODE:-} (os demais ficam em standby)"
    else
        print_field "Servidores" "nenhum dos ${total} nós respondeu na ${ZABBIX_ACTIVE_PORT}"
    fi
    print_field "Log"       "${LOG_FILE}"

    echo
    echo -e "${WHITE}  Próximos passos${RESET}"
    line

    if [[ "${ok}" != "yes" ]]; then
        echo "  1. Veja o erro:  journalctl -u zabbix-agent2 -n 30"
        echo "  2. Corrija com:  sudo bash ${BASE_DIR}/install.sh --repair"
    elif (( reach == 0 )); then
        echo "  1. Libere a SAÍDA TCP ${ZABBIX_ACTIVE_PORT} deste servidor para: ${ZABBIX_NODES[*]}"
        echo "  2. Depois confira:  sudo bash ${BASE_DIR}/install.sh --troubleshoot"
    else
        if [[ -n "${ENTIDADE:-}" ]]; then
            echo "  1. Em até 2 minutos o host \"${HOSTNAME_ZABBIX}\" aparece no Zabbix, no grupo do cliente (código ${ENTIDADE})."
        else
            echo "  1. Em até 2 minutos o host \"${HOSTNAME_ZABBIX}\" aparece em \"Aguardando cliente\"."
            echo "     Mova para o cliente no NOC: Administração > Autorregistro NZI."
        fi
        echo "  2. Garanta a ENTRADA TCP ${ZABBIX_AGENT_PORT:-10050} vinda dos servidores Zabbix (firewall externo / Security Group)."
        echo "  3. Para conferir depois:  sudo bash ${BASE_DIR}/install.sh --troubleshoot"
    fi

    echo

}
