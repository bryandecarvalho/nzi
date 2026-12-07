#!/usr/bin/env bash

########################################
# Configuração do Firewall
########################################

#
# Libera a porta do agente (10050/tcp).
#
# Com FIREWALL_RESTRICT_TO_NODES="yes" (padrão) a liberação é feita somente
# para os IPs de ZABBIX_NODES. Se a porta já estiver aberta para todos, ela
# é mantida como está (nada é removido).
#

port_open_to_all() {

    if command -v firewall-cmd &>/dev/null && systemctl is-active --quiet firewalld 2>/dev/null; then
        firewall-cmd --list-ports | grep -qw "${ZABBIX_AGENT_PORT}/tcp"
    elif command -v ufw &>/dev/null; then
        ufw status | grep -qE "^${ZABBIX_AGENT_PORT}(/tcp)?[[:space:]]+ALLOW[[:space:]]+Anywhere"
    else
        return 1
    fi

}

OPEN_TO_ALL_MSG="Porta ${ZABBIX_AGENT_PORT}/TCP aberta para QUALQUER origem. O agente só responde aos IPs do Server=, mas a porta fica exposta. Para restringir, remova a regra aberta e rode --repair."

configure_firewall() {

    local node rule
    local added=0

    info "Configurando Firewall..."

    ####################################
    # firewalld
    ####################################

    if command -v firewall-cmd &>/dev/null; then

        if systemctl is-active --quiet firewalld; then

            if firewall-cmd --list-ports | grep -qw "${ZABBIX_AGENT_PORT}/tcp"; then

                warning "${OPEN_TO_ALL_MSG}"

            elif [[ "${FIREWALL_RESTRICT_TO_NODES}" == "yes" ]]; then

                for node in "${ZABBIX_NODES[@]}"; do

                    rule="rule family=\"ipv4\" source address=\"${node}\" port port=\"${ZABBIX_AGENT_PORT}\" protocol=\"tcp\" accept"

                    if firewall-cmd --permanent --query-rich-rule="${rule}" &>/dev/null; then
                        continue
                    fi

                    firewall-cmd --permanent --add-rich-rule="${rule}" >/dev/null
                    added=$((added + 1))

                done

                if (( added > 0 )); then
                    firewall-cmd --reload >/dev/null
                fi

                success "Porta ${ZABBIX_AGENT_PORT}/TCP liberada no firewalld apenas para os servidores Zabbix."

            else

                firewall-cmd --permanent --add-port="${ZABBIX_AGENT_PORT}/tcp" >/dev/null
                firewall-cmd --reload >/dev/null

                success "Porta ${ZABBIX_AGENT_PORT}/TCP liberada no firewalld."

            fi

            return

        else

            warning "firewalld instalado, porém inativo."

        fi

    fi

    ####################################
    # UFW
    ####################################

    if command -v ufw &>/dev/null; then

        if ufw status | grep -qi "Status: active"; then

            if ufw status | grep -qE "^${ZABBIX_AGENT_PORT}(/tcp)?[[:space:]]+ALLOW[[:space:]]+Anywhere"; then

                warning "${OPEN_TO_ALL_MSG}"

            elif [[ "${FIREWALL_RESTRICT_TO_NODES}" == "yes" ]]; then

                # ufw ignora regra que já existe, então reaplicar é seguro
                for node in "${ZABBIX_NODES[@]}"; do
                    ufw allow from "${node}" to any port "${ZABBIX_AGENT_PORT}" proto tcp >/dev/null
                done

                success "Porta ${ZABBIX_AGENT_PORT}/TCP liberada no UFW apenas para os servidores Zabbix."

            else

                ufw allow "${ZABBIX_AGENT_PORT}/tcp" >/dev/null

                success "Porta ${ZABBIX_AGENT_PORT}/TCP liberada no UFW."

            fi

            return

        else

            warning "UFW instalado, porém inativo."

        fi

    fi

    ####################################
    # Nenhum firewall encontrado
    ####################################

    warning "Nenhum firewall ativo encontrado. Etapa ignorada."

}
