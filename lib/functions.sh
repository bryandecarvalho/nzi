#!/usr/bin/env bash

########################################
# Verifica Root
########################################

check_root() {

    if [[ $EUID -ne 0 ]]; then

        echo
        echo -e "${RED}Este instalador deve ser executado como root.${RESET}"
        echo

        exit 1

    fi

}

########################################
# Terminal sem UTF-8 mostra ═ como ▒: usa ASCII nesse caso
########################################

sep_char() {

    if [[ "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" =~ [Uu][Tt][Ff]-?8 ]]; then
        echo "$1"
    else
        echo "$2"
    fi

}

########################################
# Separador Principal
########################################

# (tr trabalha por byte e quebra caracteres UTF-8 como ═: troca pela expansão do bash)
repeat_char() {

    local s
    s="$(printf '%*s' "$2" '')"
    echo "${s// /$1}"

}

separator() {

    repeat_char "$(sep_char '═' '=')" 66

}

########################################
# Linha Secundária
########################################

line() {

    repeat_char "$(sep_char '─' '-')" 66

}

########################################
# Título
########################################

title() {

    echo
    separator
    echo "▶ $1"
    separator
    echo

}

########################################
# Etapas numeradas: "[3/7] Instalando o Zabbix Agent2"
########################################

STEP_N=0
STEP_TOTAL=0

step() {

    STEP_N=$((STEP_N + 1))
    echo
    echo -e "${CYAN}[${STEP_N}/${STEP_TOTAL}]${RESET} ${WHITE}$1${RESET}"
    line

}

########################################
# Roda um comando com a saída só no log (/var/log/nzi.log).
# Se falhar, mostra as últimas linhas na tela e devolve o mesmo código.
########################################

# Arquivo de log gravável (ou /dev/null, ex.: testes sem root)
log_target() {

    local f="${NZI_LOG:-${LOG_FILE:-/dev/null}}"   # NZI_LOG: só para testes

    if [[ -w "${f}" ]] || { [[ ! -e "${f}" ]] && [[ -w "$(dirname "${f}")" ]]; }; then
        echo "${f}"
    else
        echo /dev/null
    fi

}

quiet() {

    local out rc=0

    out="$(mktemp)"
    "$@" >"${out}" 2>&1 || rc=$?

    { echo "\$ $*"; cat "${out}"; } >>"$(log_target)"

    if (( rc != 0 )); then
        echo -e "${RED}[ERRO]${RESET} Falhou (código ${rc}): $*"
        tail -n 15 "${out}" | sed "s/^/    ${DIM}|${RESET} /"
        echo "    (saída completa em ${LOG_FILE:-tela})"
    fi

    rm -f "${out}"
    return "${rc}"

}

########################################
# Campo formatado
########################################

print_field() {

    printf "  %-16s %s\n" "$1" "$2"

}

########################################
# Pausa
########################################

pause() {

    echo
    read -rp "Pressione ENTER para continuar..."

}

########################################
# Mensagens
########################################

info() {

    echo -e "${BLUE}[INFO]${RESET} $1"

}

success() {

    echo -e "${GREEN}[ OK ]${RESET} $1"

}

warning() {

    echo -e "${YELLOW}[WARN]${RESET} $1"

}

error() {

    echo
    echo -e "${RED}[ERRO]${RESET} $1"
    echo

    exit 1

}

########################################
# Carrega Bibliotecas
########################################

load_library() {

    local FILE="$1"

    if [[ ! -f "${FILE}" ]]; then
        error "Biblioteca não encontrada: ${FILE}"
    fi

    # shellcheck source=/dev/null
    source "${FILE}"

}