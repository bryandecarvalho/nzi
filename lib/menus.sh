#!/usr/bin/env bash

########################################
# Variáveis Globais
########################################

OS=""
OS_VERSION=""
OS_MAJOR_VERSION=""
PACKAGE_MANAGER=""
INSTALL_MODE=""
HOSTNAME_ZABBIX=""

########################################
# Detecta Sistema Operacional
########################################

detect_os() {

    info "Detectando sistema operacional..."

    if [[ ! -f /etc/os-release ]]; then
        error "Não foi possível detectar o sistema operacional."
    fi

    source /etc/os-release

    case "${ID}" in

        almalinux)

            OS="AlmaLinux"
            PACKAGE_MANAGER="dnf"
            ;;

        rocky)

            OS="Rocky Linux"
            PACKAGE_MANAGER="dnf"
            ;;

        rhel)

            OS="Red Hat Enterprise Linux"
            PACKAGE_MANAGER="dnf"
            ;;

        cloudlinux)

            OS="CloudLinux"
            PACKAGE_MANAGER="dnf"
            ;;

        ol)

            OS="Oracle Linux"
            PACKAGE_MANAGER="dnf"
            ;;

        centos)

            OS="CentOS"
            PACKAGE_MANAGER="yum"
            ;;

        ubuntu)

            OS="Ubuntu"
            PACKAGE_MANAGER="apt"
            ;;

        debian)

            OS="Debian"
            PACKAGE_MANAGER="apt"
            ;;

        *)

            error "Sistema operacional não suportado: ${PRETTY_NAME}"

            ;;

    esac

    OS_VERSION="${VERSION_ID}"
    OS_MAJOR_VERSION="${VERSION_ID%%.*}"

    success "Sistema detectado: ${OS} ${OS_VERSION}"

}

########################################
# Seleção do Modo de Instalação
########################################

select_install_mode() {

    while true; do

        clear
        banner

        title "Modo de Instalação"

        echo "[1] Instalação Completa (Recomendado)"
        echo
        echo "    • Instala o Zabbix Agent2"
        echo "    • Instala todos os Plugins"
        echo "    • Configura automaticamente o Agent2"
        echo "    • Configura o Firewall"
        echo "    • Habilita e inicia o serviço"
        echo

        echo "[2] Diagnóstico (troubleshoot)"
        echo
        echo "    • Verifica versão, serviço, configuração, porta e rede"
        echo "    • Não altera nada"
        echo

        echo "[3] Reparar"
        echo
        echo "    • Troca o Agent2 de versão errada pela versão certa"
        echo "    • Reaplica configuração, plugins, firewall e serviço"
        echo "    • Mantém o Hostname atual"
        echo

        echo "[0] Sair"
        echo

        read -rp "Digite a opção: " OPTION

        case "${OPTION}" in

            1)

                INSTALL_MODE="Completa"
                break
                ;;

            2)

                MODE="troubleshoot"
                break
                ;;

            3)

                MODE="repair"
                break
                ;;

            0)

                clear
                exit 0
                ;;

            *)

                warning "Opção inválida."
                sleep 1
                ;;

        esac

    done

}

########################################
# Hostname
########################################

ask_hostname() {

    clear
    banner

    title "Hostname"

    HOSTNAME_ZABBIX="$(hostnamectl --static 2>/dev/null || hostname)"
    HOSTNAME_FQDN="$(hostname -f 2>/dev/null || true)"

    if [[ -z "${HOSTNAME_FQDN}" || "${HOSTNAME_FQDN}" == "${HOSTNAME_ZABBIX}" ]]; then
        HOSTNAME_FQDN="Não configurado"
    fi

    echo "Hostname detectado : ${HOSTNAME_ZABBIX}"
    echo "FQDN              : ${HOSTNAME_FQDN}"
    echo

    while true; do

        read -rp "Utilizar este hostname? (S/N): " RESP

        case "${RESP^^}" in

            S)

                break
                ;;

            N)

                while true; do

                    read -rp "Digite o hostname desejado: " HOSTNAME_ZABBIX

                    if valid_hostname "${HOSTNAME_ZABBIX}"; then
                        break 2
                    fi

                    warning "Hostname inválido: use só letras, números, ponto, espaço, _ e -."

                done

                ;;

            *)

                warning "Opção inválida."
                ;;

        esac

    done

}

########################################
# Código do cliente (entidade)
########################################

ask_entidade() {

    clear
    banner

    title "Cliente"

    echo "Código do cliente cadastrado no NOC (Administração > Autorregistro NZI)."
    echo "Com o código, o host entra sozinho no grupo do cliente."
    echo "Deixe em branco se não souber: o host vai para \"Aguardando cliente\"."
    echo

    while true; do

        read -rp "Código do cliente (ex.: nck): " ENTIDADE

        ENTIDADE="${ENTIDADE,,}"
        ENTIDADE="${ENTIDADE// /}"

        if [[ -z "${ENTIDADE}" ]] || valid_entidade "${ENTIDADE}"; then
            ENTIDADE_SET="yes"
            break
        fi

        warning "Código inválido: use de 2 a 32 caracteres, letras minúsculas, números e hífen."

    done

}

########################################
# Resumo
########################################

show_summary() {

    clear
    banner

    title "Resumo da Instalação"

    print_field "Sistema"       "${OS}"
    print_field "Versão"        "${OS_VERSION}"
    print_field "Gerenciador"   "${PACKAGE_MANAGER}"
    print_field "Hostname"      "${HOSTNAME_ZABBIX}"
    print_field "Cliente"       "${ENTIDADE:-<nenhum: Aguardando cliente>}"
    print_field "Modo"          "${INSTALL_MODE}"

    echo

}