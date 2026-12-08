#!/usr/bin/env bash

########################################
# Configuração do Zabbix Agent
########################################

#
# Detecta qual agente está instalado (Agent2 ou Agent clássico) e define
# AGENT_SERVICE e AGENT_CONF.
#
# Variáveis NZI_CONF / NZI_SERVICE permitem forçar os valores (testes).
#

detect_agent() {

    local f

    AGENT_SERVICE=""
    AGENT_CONF=""

    if [[ -n "${NZI_CONF:-}" ]]; then

        AGENT_CONF="${NZI_CONF}"
        AGENT_SERVICE="${NZI_SERVICE:-zabbix-agent2}"
        return 0

    fi

    if systemctl is-active --quiet zabbix-agent2 2>/dev/null \
        && [[ -f /etc/zabbix/zabbix_agent2.conf ]]; then

        AGENT_SERVICE="zabbix-agent2"
        AGENT_CONF="/etc/zabbix/zabbix_agent2.conf"

    elif systemctl is-active --quiet zabbix-agent 2>/dev/null; then

        AGENT_SERVICE="zabbix-agent"

        for f in /etc/zabbix/zabbix_agentd.conf /etc/zabbix_agentd.conf; do
            if [[ -f "${f}" ]]; then
                AGENT_CONF="${f}"
                break
            fi
        done

    elif [[ -f /etc/zabbix/zabbix_agent2.conf ]]; then

        AGENT_SERVICE="zabbix-agent2"
        AGENT_CONF="/etc/zabbix/zabbix_agent2.conf"

    else

        AGENT_SERVICE="zabbix-agent"

        for f in /etc/zabbix/zabbix_agentd.conf /etc/zabbix_agentd.conf; do
            if [[ -f "${f}" ]]; then
                AGENT_CONF="${f}"
                break
            fi
        done

    fi

    if [[ -z "${AGENT_CONF}" ]]; then
        error "Arquivo de configuração do Zabbix não encontrado."
    fi

}

########################################
# Backup (preserva dono, permissões e data)
########################################

backup_conf() {

    BACKUP_FILE="${AGENT_CONF}.bak.$(date +%F_%H%M%S)"

    cp -p "${AGENT_CONF}" "${BACKUP_FILE}"

    info "Backup criado: ${BACKUP_FILE}"

}

########################################
# Define um parâmetro no arquivo de configuração
#
#  - se já existir (descomentado): substitui
#  - se existir comentado: insere logo abaixo do comentário
#  - se não existir: acrescenta no final do arquivo
########################################

set_conf_param() {

    local key="$1"
    local value="$2"
    local file="$3"
    local tmp

    if grep -qE "^[[:space:]]*${key}=" "${file}"; then

        sed -i -E "s|^[[:space:]]*${key}=.*|${key}=${value}|" "${file}"

    elif grep -qE "^[[:space:]]*#[[:space:]]*${key}=" "${file}"; then

        tmp="$(mktemp)"

        awk -v k="${key}" -v v="${value}" '
            { print }
            !done && $0 ~ "^[[:space:]]*#[[:space:]]*" k "=" { print k "=" v; done = 1 }
        ' "${file}" > "${tmp}"

        cat "${tmp}" > "${file}"
        rm -f "${tmp}"

    else

        printf '%s=%s\n' "${key}" "${value}" >> "${file}"

    fi

}

########################################
# Lê o valor atual de um parâmetro (última ocorrência ativa)
########################################

get_conf_param() {

    local key="$1"
    local file="$2"

    grep -E "^[[:space:]]*${key}=" "${file}" 2>/dev/null | tail -n 1 | cut -d= -f2- || true

}

########################################
# Código do cliente e HostMetadata
########################################

valid_entidade() {

    [[ "$1" =~ ^[a-z0-9][a-z0-9-]{1,31}$ ]]

}

host_metadata() {

    # O ";" no fim evita que "nck" case também com "nckx".
    if [[ -n "${ENTIDADE:-}" ]]; then
        echo "${ZABBIX_HOST_METADATA} entidade=${ENTIDADE};"
    else
        echo "${ZABBIX_HOST_METADATA}"
    fi

}

# Código já gravado no agente (para mostrar e manter no --reconfigure).
current_entidade() {

    get_conf_param HostMetadata "$1" | sed -n 's/.*entidade=\([a-z0-9-]*\);.*/\1/p'

}

########################################
# Confere se Server/ServerActive ficaram como esperado
########################################

verify_conf() {

    [[ "$(get_conf_param Server "${AGENT_CONF}")" == "${ZABBIX_SERVER}" ]] \
        && [[ "$(get_conf_param ServerActive "${AGENT_CONF}")" == "${ZABBIX_SERVER_ACTIVE}" ]]

}

########################################
# Avisa se algum arquivo de Include redefine Server/ServerActive
# (o agente recusa parâmetro repetido e não sobe)
########################################

check_includes() {

    local found

    found="$(grep -lE '^[[:space:]]*(Server|ServerActive)=' \
        "$(dirname "${AGENT_CONF}")"/zabbix_agent*.d/*.conf 2>/dev/null || true)"

    if [[ -n "${found}" ]]; then
        warning "Server/ServerActive também definido em: ${found//$'\n'/, }"
        warning "Remova de lá, senão o agente pode não iniciar."
    fi

}

########################################
# Hostname aceito pelo Zabbix: letras, números, ponto, espaço, _ e -.
# Barra também | & e quebra de linha (injetariam linhas no arquivo do agente).
########################################

valid_hostname() {

    [[ "$1" =~ ^[A-Za-z0-9._\ -]{1,128}$ ]]

}

########################################
# Configuração durante a instalação
########################################

configure_agent() {

    info "Configurando Zabbix Agent..."

    # Na instalação o alvo é sempre o Agent2 recém-instalado (detect_agent
    # escolheria o agente clássico se ele estivesse rodando).
    AGENT_SERVICE="zabbix-agent2"
    AGENT_CONF="${NZI_CONF:-/etc/zabbix/zabbix_agent2.conf}"

    backup_conf

    local host="${HOSTNAME_ZABBIX:-}"

    if [[ -z "${host}" ]]; then
        host="$(hostname -f 2>/dev/null || hostname)"
    fi

    if ! valid_hostname "${host}"; then
        error "Hostname inválido: '${host}'. Use só letras, números, ponto, espaço, _ e - (até 128)."
    fi

    set_conf_param "Hostname"     "${host}"                 "${AGENT_CONF}"
    set_conf_param "Server"       "${ZABBIX_SERVER}"        "${AGENT_CONF}"
    set_conf_param "ServerActive" "${ZABBIX_SERVER_ACTIVE}" "${AGENT_CONF}"
    set_conf_param "HostMetadata" "$(host_metadata)"        "${AGENT_CONF}"

    if ! verify_conf; then
        cp -p "${BACKUP_FILE}" "${AGENT_CONF}"
        error "Não foi possível gravar Server/ServerActive. Arquivo restaurado do backup."
    fi

    check_includes

    success "Arquivo configurado: ${AGENT_CONF}"

}

########################################
# Reconfiguração de um agente JÁ instalado
#
# Altera somente Server e ServerActive (não mexe em Hostname).
# Faz backup, reinicia o serviço e REVERTE sozinho se o agente não voltar.
# Com DRY_RUN=yes apenas mostra o que seria alterado.
########################################

reconfigure_agent() {

    title "Reconfiguração do Zabbix Agent"

    detect_agent

    local cur_s cur_sa cur_meta new_meta cur_ent

    cur_s="$(get_conf_param Server "${AGENT_CONF}")"
    cur_sa="$(get_conf_param ServerActive "${AGENT_CONF}")"
    cur_meta="$(get_conf_param HostMetadata "${AGENT_CONF}")"
    cur_ent="$(current_entidade "${AGENT_CONF}")"

    # Sem --entidade, o código que já está no agente é mantido.
    if [[ "${ENTIDADE_SET}" == "yes" ]]; then
        new_meta="$(host_metadata)"
    else
        new_meta="${cur_meta}"
    fi

    print_field "Serviço"        "${AGENT_SERVICE}"
    print_field "Arquivo"        "${AGENT_CONF}"
    print_field "Server atual"   "${cur_s:-<não definido>}"
    print_field "Server novo"    "${ZABBIX_SERVER}"
    print_field "Active atual"   "${cur_sa:-<não definido>}"
    print_field "Active novo"    "${ZABBIX_SERVER_ACTIVE}"
    print_field "Cliente atual"  "${cur_ent:-<nenhum>}"
    if [[ "${ENTIDADE_SET}" == "yes" ]]; then
        print_field "Cliente novo" "${ENTIDADE:-<nenhum>}"
    fi

    echo

    if [[ "${cur_s}" == "${ZABBIX_SERVER}" && "${cur_sa}" == "${ZABBIX_SERVER_ACTIVE}" && "${cur_meta}" == "${new_meta}" ]]; then

        success "O agente já está configurado com os servidores atuais."
        configure_firewall
        check_connectivity
        return 0

    fi

    if [[ "${DRY_RUN}" == "yes" ]]; then

        check_includes
        warning "Dry-run: nenhuma alteração foi feita."
        return 0

    fi

    backup_conf

    set_conf_param "Server"       "${ZABBIX_SERVER}"        "${AGENT_CONF}"
    set_conf_param "ServerActive" "${ZABBIX_SERVER_ACTIVE}" "${AGENT_CONF}"
    if [[ "${ENTIDADE_SET}" == "yes" ]]; then
        set_conf_param "HostMetadata" "${new_meta}" "${AGENT_CONF}"
    fi

    if ! verify_conf; then
        cp -p "${BACKUP_FILE}" "${AGENT_CONF}"
        error "Não foi possível gravar Server/ServerActive. Arquivo restaurado do backup."
    fi

    check_includes

    info "Reiniciando ${AGENT_SERVICE}..."

    systemctl restart "${AGENT_SERVICE}" || true
    sleep 2

    if ! systemctl is-active --quiet "${AGENT_SERVICE}"; then

        warning "O serviço não voltou. Restaurando o backup..."

        cp -p "${BACKUP_FILE}" "${AGENT_CONF}"
        systemctl restart "${AGENT_SERVICE}" || true

        error "Reconfiguração revertida. Verifique: journalctl -u ${AGENT_SERVICE}"

    fi

    success "Agente reconfigurado e em execução."

    configure_firewall

    check_connectivity

}
