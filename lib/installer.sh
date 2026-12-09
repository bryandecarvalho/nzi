#!/usr/bin/env bash

########################################
# Seleciona automaticamente a versão
# do Zabbix
########################################

select_zabbix_version() {

    case "${OS}" in

        "CloudLinux"|"CentOS")

            if [[ "${OS_MAJOR_VERSION}" == "7" ]]; then
                ZABBIX_VERSION="6.0"
            else
                ZABBIX_VERSION="${DEFAULT_ZABBIX_VERSION}"
            fi
            ;;

        *)

            ZABBIX_VERSION="${DEFAULT_ZABBIX_VERSION}"
            ;;

    esac

    info "Versão do Zabbix: ${ZABBIX_VERSION}"

}

########################################
# Obtém URL do repositório
########################################

get_repository_url() {

    local KEY

    case "${OS}" in

        "AlmaLinux")

            KEY="almalinux:${OS_MAJOR_VERSION}"
            ;;

        "Rocky Linux")

            KEY="rocky:${OS_MAJOR_VERSION}"
            ;;

        "Red Hat Enterprise Linux")

            KEY="rhel:${OS_MAJOR_VERSION}"
            ;;

        "Oracle Linux")

            KEY="oracle:${OS_MAJOR_VERSION}"
            ;;

        "CloudLinux")

            KEY="cloudlinux:${OS_MAJOR_VERSION}"
            ;;

        "CentOS")

            KEY="centos:${OS_MAJOR_VERSION}"
            ;;

        "Ubuntu")

            KEY="ubuntu:${OS_VERSION}"
            ;;

        "Debian")

            KEY="debian:${OS_MAJOR_VERSION}"
            ;;

        *)

            error "Sistema operacional não suportado."
            ;;

    esac

    REPO_URL="${ZABBIX_REPOS[$KEY]}"

    if [[ -z "${REPO_URL}" ]]; then
        error "Não existe um repositório cadastrado para ${KEY}"
    fi

}

########################################
# Instala Repositório
########################################

install_repository() {

    info "Instalando repositório do Zabbix..."

    get_repository_url

    info "URL: ${REPO_URL}"

    ####################################
    # Validação
    ####################################

    if ! curl --silent --head --fail "${REPO_URL}" >/dev/null; then

        error "Repositório indisponível:

${REPO_URL}"

    fi

    ####################################
    # RPM
    ####################################

    case "${PACKAGE_MANAGER}" in

        dnf|yum)

            # Repositório de outra versão (ex.: 6.0 -> 7.4): troca.
            # Da mesma versão: mantém (rpm -Uvh falharia na reexecução).
            if rpm -q zabbix-release &>/dev/null \
                && [[ "$(rpm -q --qf '%{VERSION}' zabbix-release)" != "${ZABBIX_VERSION}" ]]; then
                quiet rpm -e --nodeps zabbix-release
            fi

            rpm -q zabbix-release &>/dev/null || quiet rpm -Uvh "${REPO_URL}"

            if command -v dnf >/dev/null 2>&1; then
                quiet dnf clean all
            else
                quiet yum clean all
            fi

            ;;

        apt)

            local deb
            deb="$(mktemp --suffix=.deb)"

            quiet curl -fsSL "${REPO_URL}" -o "${deb}"
            quiet dpkg -i "${deb}"
            rm -f "${deb}"

            quiet apt-get update

            ;;

    esac

    success "Repositório instalado."

}

########################################
# Instala Agent2
########################################

install_agent() {

    info "Instalando Zabbix Agent2..."

    case "${PACKAGE_MANAGER}" in

        dnf)

            quiet dnf install -y zabbix-agent2
            ;;

        yum)

            quiet yum install -y zabbix-agent2
            ;;

        apt)

            quiet env DEBIAN_FRONTEND=noninteractive apt-get install -y zabbix-agent2
            ;;

        *)

            error "Gerenciador de pacotes não suportado."
            ;;

    esac

    success "Zabbix Agent2 instalado ($(zabbix_agent2 -V 2>/dev/null | head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo "${ZABBIX_VERSION}"))."

}