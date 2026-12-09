#!/usr/bin/env bash

banner() {

    # Só limpa a tela em uso interativo (no --yes e em log, a saída fica inteira)
    if [[ "${NZI_TTY:-no}" == "yes" && "${ASSUME_YES:-no}" != "yes" ]]; then
        clear
    fi

    echo -e "${CYAN}"
    separator
    echo "  NZI - ${SCRIPT_NAME} ${SCRIPT_VERSION}"
    echo "  Zabbix Agent2 para o monitoramento ${SCRIPT_COMPANY} (DC1 + DC2)"
    separator
    echo -e "${RESET}"

}
