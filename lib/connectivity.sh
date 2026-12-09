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
    NZI_ACTIVE_NODE=""
    local total="${#ZABBIX_NODES[@]}"

    info "Testando conectividade com os servidores Zabbix (porta ${ZABBIX_ACTIVE_PORT})..."

    local up=() down=()

    for node in "${ZABBIX_NODES[@]}"; do

        if timeout 3 bash -c "exec 3<>/dev/tcp/${node}/${ZABBIX_ACTIVE_PORT}" 2>/dev/null; then
            up+=("${node}")
            reachable=$((reachable + 1))
        else
            down+=("${node}")
        fi

    done

    if (( reachable == 0 )); then

        for node in "${down[@]}"; do
            info "${node}:${ZABBIX_ACTIVE_PORT} sem resposta."
        done

        warning "Nenhum servidor Zabbix respondeu em ${ZABBIX_ACTIVE_PORT}."
        warning "Checks ativos não vão chegar ao Zabbix. Verifique a SAÍDA deste servidor para os nós na"
        warning "porta ${ZABBIX_ACTIVE_PORT}/tcp (firewall local, do datacenter ou Security Group da AWS) e se o"
        warning "nó ativo do Zabbix escuta no IP público. Teste: nc -vz ${ZABBIX_NODES[0]} ${ZABBIX_ACTIVE_PORT}"

    else

        success "Conexão OK: nó ativo ${up[*]} (porta ${ZABBIX_ACTIVE_PORT})."

        if (( ${#down[@]} > 0 )); then
            info "Os outros ${#down[@]} de ${total} nós estão em standby (só o nó ativo escuta); o agente troca sozinho se houver failover."
        fi

    fi

    NZI_REACHABLE="${reachable}"
    NZI_ACTIVE_NODE="${up[*]}"

    return 0

}
