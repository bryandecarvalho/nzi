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
    NZI_REACHABLE=0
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
        warning "Checks ativos não vão chegar ao Zabbix. Verifique a SAÍDA deste servidor para os nós na"
        warning "porta ${ZABBIX_ACTIVE_PORT}/tcp (firewall local, do datacenter ou Security Group da AWS) e se o"
        warning "nó ativo do Zabbix escuta no IP público. Teste: nc -vz ${ZABBIX_NODES[0]} ${ZABBIX_ACTIVE_PORT}"

    else

        success "${reachable} de ${total} servidor(es) alcançável(is)."

    fi

    NZI_REACHABLE="${reachable}"

    return 0

}
