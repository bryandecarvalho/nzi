#!/usr/bin/env bash

# Terminal de verdade? (antes do tee do log, que tira o TTY da saída)
NZI_TTY=no
[[ -t 1 ]] && NZI_TTY=yes

# Sem cor quando não é terminal ou com NO_COLOR (https://no-color.org)
if [[ "${NZI_TTY}" == "yes" && -z "${NO_COLOR:-}" ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    WHITE='\033[1;37m'
    DIM='\033[2m'
    RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' CYAN='' WHITE='' DIM='' RESET=''
fi
