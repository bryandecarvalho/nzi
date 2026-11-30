#!/usr/bin/env bash

########################################
# Teste de conectividade com os servidores Zabbix
########################################

#
# Testa a conexão TCP do agente até cada nó na porta de checks ativos
# (10051). É um teste informativo e nunca interrompe a instalação.
#
# Observação: em um cluster HA apenas o nó ATIVO escuta na 10051. Os nós
# em standby podem aparecer como "não alcançável" mesmo com a rede correta.
#

check_connectivity() {

    local node
    local reachable=0
    local total="${#ZABBIX_NODES[@]}"

    info "Testando conectividade com os servidores Zabbix (porta ${ZABBIX_ACTIVE_PORT})..."

    for node in "${ZABBIX_NODES[@]}"; do

        if timeout 3 bash -c "exec 3<>/dev/tcp/${node}/${ZABBIX_ACTIVE_PORT}" 2>/dev/null; then

            success "${node}:${ZABBIX_ACTIVE_PORT} alcançável."
            reachable=$((reachable + 1))

        else

            info "${node}:${ZABBIX_ACTIVE_PORT} sem resposta (nó em standby ou bloqueio de rede)."

        fi

    done

    if (( reachable == 0 )); then

        warning "Nenhum servidor Zabbix respondeu em ${ZABBIX_ACTIVE_PORT}."
        warning "Verifique firewall, rotas e, na AWS, o Security Group (liberar ${ZABBIX_AGENT_PORT}/tcp dos nós)."

    else

        success "${reachable} de ${total} servidor(es) alcançável(is)."

    fi

    return 0

}
