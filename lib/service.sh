#!/usr/bin/env bash

########################################
# Inicialização do Serviço
########################################

start_service() {

    info "Inicializando Zabbix Agent2..."

    #
    # Recarrega o systemd
    #

    systemctl daemon-reload

    #
    # O agente clássico usa a mesma porta 10050: o Agent2 não sobe junto com ele
    #

    if systemctl is-active --quiet zabbix-agent 2>/dev/null \
        || systemctl is-enabled --quiet zabbix-agent 2>/dev/null; then

        warning "Zabbix Agent clássico encontrado: parando e desativando (o Agent2 o substitui)."
        systemctl disable --now zabbix-agent >/dev/null 2>&1 || true

    fi

    #
    # Habilita na inicialização
    #

    systemctl enable zabbix-agent2 >/dev/null

    #
    # Reinicia o serviço
    #

    systemctl restart zabbix-agent2

    #
    # Verifica se iniciou
    #

    if systemctl is-active --quiet zabbix-agent2; then

        success "Serviço iniciado com sucesso."

    else

        error "Não foi possível iniciar o serviço Zabbix Agent2."

    fi

}