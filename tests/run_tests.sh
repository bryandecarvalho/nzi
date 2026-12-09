#!/usr/bin/env bash
# Teste local do NZI (nao toca em servidores): usa arquivos temporarios e stub de systemctl.
set -uo pipefail
R="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
pass=0; fail=0
ok()   { echo "  PASS  $1"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $1"; fail=$((fail+1)); }
chk()  { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

echo "== sintaxe (bash -n)"
for f in "$R"/install.sh "$R"/conf/*.sh "$R"/lib/*.sh; do bash -n "$f" && ok "$(basename $f)" || bad "$(basename $f)"; done

echo "== config: strings geradas"
( source "$R/conf/config.sh"
  [[ "$ZABBIX_SERVER" == "177.101.144.42,177.101.144.43,177.101.156.68,177.101.156.69" ]] && echo OK1
  [[ "$ZABBIX_SERVER_ACTIVE" == "177.101.144.42;177.101.144.43;177.101.156.68;177.101.156.69" ]] && echo OK2 ) > "$T/cfg.out"
chk "Server separado por virgula"       "grep -q OK1 $T/cfg.out"
chk "ServerActive separado por ponto e virgula" "grep -q OK2 $T/cfg.out"

load() {
  set +u
  source "$R/conf/config.sh"; source "$R/lib/colors.sh"; source "$R/lib/functions.sh"
  source "$R/lib/configure.sh"; source "$R/lib/connectivity.sh"; source "$R/lib/firewall.sh"; source "$R/lib/maintenance.sh"
  source "$R/lib/summary.sh"
  set -u
  systemctl() { return 0; }          # stub: nada de systemd real
  sleep() { :; }
}

echo "== reconfigure: arquivo no formato antigo"
cat > "$T/a.conf" <<'EOF'
# Server=127.0.0.1
Server=node01.centralserver.com.br,node02.centralserver.com.br
ServerActive=node01.centralserver.com.br,node02.centralserver.com.br
Hostname=meu-host
LogFile=/var/log/zabbix/zabbix_agentd.log
EOF
cp -p "$T/a.conf" "$T/a.orig"
( load; export NZI_CONF="$T/a.conf"; DRY_RUN=yes; reconfigure_agent ) > "$T/dry.out" 2>&1
chk "dry-run nao altera o arquivo"      "cmp -s $T/a.conf $T/a.orig"
chk "dry-run avisa que nada foi feito"  "grep -q 'Dry-run' $T/dry.out"
( load; export NZI_CONF="$T/a.conf"; DRY_RUN=no; reconfigure_agent ) > "$T/run.out" 2>&1
chk "Server atualizado"        "grep -qx 'Server=177.101.144.42,177.101.144.43,177.101.156.68,177.101.156.69' $T/a.conf"
chk "ServerActive atualizado"  "grep -qx 'ServerActive=177.101.144.42;177.101.144.43;177.101.156.68;177.101.156.69' $T/a.conf"
chk "Hostname preservado"      "grep -qx 'Hostname=meu-host' $T/a.conf"
chk "demais linhas preservadas" "grep -qx 'LogFile=/var/log/zabbix/zabbix_agentd.log' $T/a.conf"
chk "backup criado"            "ls $T/a.conf.bak.* >/dev/null 2>&1"
chk "backup igual ao original" "cmp -s \$(ls $T/a.conf.bak.* | head -1) $T/a.orig"
cp -p "$T/a.conf" "$T/a.after1"
( load; export NZI_CONF="$T/a.conf"; DRY_RUN=no; reconfigure_agent ) > "$T/run2.out" 2>&1
chk "idempotente (2a execucao nao muda nada)" "cmp -s $T/a.conf $T/a.after1"
chk "2a execucao informa que ja esta configurado" "grep -q 'já está configurado' $T/run2.out"

echo "== set_conf_param: casos de borda"
printf '# ServerActive=127.0.0.1\nLogFile=/x\n' > "$T/b.conf"
( load; set_conf_param ServerActive "A;B" "$T/b.conf" )
chk "insere abaixo da linha comentada" "[[ \$(grep -n '^ServerActive=A;B' $T/b.conf | cut -d: -f1) == 2 ]]"
printf 'LogFile=/x\n' > "$T/c.conf"
( load; set_conf_param Server "1.1.1.1" "$T/c.conf" )
chk "acrescenta quando nao existe"     "grep -qx 'Server=1.1.1.1' $T/c.conf"
printf 'Hostname=Zabbix server\nHostname=node01\n' > "$T/d.conf"
( load; set_conf_param Hostname "novo" "$T/d.conf" )
chk "linhas duplicadas ficam iguais"   "[[ \$(grep -c '^Hostname=novo$' $T/d.conf) == 2 ]]"

echo "== configure_agent (instalacao): usa o hostname escolhido"
printf '# Server=127.0.0.1\nServer=127.0.0.1\nServerActive=127.0.0.1\nHostname=Zabbix server\n' > "$T/e.conf"
( load; export NZI_CONF="$T/e.conf"; HOSTNAME_ZABBIX="host-escolhido"; configure_agent ) > "$T/inst.out" 2>&1
chk "Hostname = o escolhido no menu"   "grep -qx 'Hostname=host-escolhido' $T/e.conf"
chk "Server gravado na instalacao"     "grep -qx 'Server=177.101.144.42,177.101.144.43,177.101.156.68,177.101.156.69' $T/e.conf"

chk "HostMetadata para autorregistro"  "grep -qx 'HostMetadata=nzi so=linux' $T/e.conf"

echo "== entidade (codigo do cliente)"
( load; valid_entidade nck && valid_entidade oab-ba && ! valid_entidade 'NCK' && ! valid_entidade 'a' && ! valid_entidade 'nck;x' && ! valid_entidade '-nck' && echo OK ) > "$T/v.out" 2>&1
chk "formato do codigo validado"       "grep -q OK $T/v.out"
( load; ENTIDADE=nck; host_metadata ) > "$T/m1.out"
chk "metadata com entidade e ;"        "grep -qx 'nzi so=linux entidade=nck;' $T/m1.out"
( load; ENTIDADE=; host_metadata ) > "$T/m2.out"
chk "metadata sem entidade"            "grep -qx 'nzi so=linux' $T/m2.out"
printf 'Server=x\nServerActive=x\nHostname=h\n' > "$T/f.conf"
( load; export NZI_CONF="$T/f.conf"; HOSTNAME_ZABBIX=h; ENTIDADE=nck; ENTIDADE_SET=yes; configure_agent ) > /dev/null 2>&1
chk "instalacao grava a entidade"      "grep -qx 'HostMetadata=nzi so=linux entidade=nck;' $T/f.conf"
( load; current_entidade "$T/f.conf" ) > "$T/ce.out"
chk "le a entidade gravada"            "grep -qx nck $T/ce.out"
cp -p "$T/f.conf" "$T/f.before"
( load; export NZI_CONF="$T/f.conf"; DRY_RUN=no; reconfigure_agent ) > /dev/null 2>&1
chk "--reconfigure sem --entidade mantem o codigo" "grep -qx 'HostMetadata=nzi so=linux entidade=nck;' $T/f.conf"
( load; export NZI_CONF="$T/f.conf"; DRY_RUN=no; ENTIDADE=oab-ba; ENTIDADE_SET=yes; reconfigure_agent ) > /dev/null 2>&1
chk "--reconfigure --entidade troca o codigo" "grep -qx 'HostMetadata=nzi so=linux entidade=oab-ba;' $T/f.conf"
chk "--entidade invalida falha"        "! bash \"$R/install.sh\" --entidade='NCK X' --reconfigure >/dev/null 2>&1"
chk "--help mostra --entidade"         "bash \"$R/install.sh\" --help | grep -q -- '--entidade'"

echo "== install.sh: argumentos"
chk "--version"                "bash \"$R/install.sh\" --version | grep -qF \"\$(cat \"$R/VERSION\")\""
chk "--help lista --reconfigure" "bash \"$R/install.sh\" --help | grep -q -- '--reconfigure'"
chk "opcao invalida falha"     "! bash \"$R/install.sh\" --xyz >/dev/null 2>&1"
chk "--dry-run sozinho falha"  "! bash \"$R/install.sh\" --dry-run >/dev/null 2>&1"

echo "== connectivity: nao interrompe e termina com sucesso"
( load; check_connectivity ) > "$T/conn.out" 2>&1
chk "check_connectivity retorna 0" "( load; check_connectivity ) >/dev/null 2>&1"
# só o 2º nó responde (HA): uma linha OK com o nó ativo, standby sem "sem resposta"
( load; timeout() { [[ "$4" == *"/${ZABBIX_NODES[1]}/"* ]]; }; check_connectivity; echo "ATIVO=$NZI_ACTIVE_NODE REACH=$NZI_REACHABLE" ) > "$T/conn2.out" 2>&1
chk "HA: mostra o no ativo"          "grep -q 'Conexão OK: nó ativo' $T/conn2.out && grep -q 'REACH=1' $T/conn2.out"
chk "HA: standby nao vira falha"     "! grep -q 'sem resposta' $T/conn2.out && grep -q 'standby' $T/conn2.out"
( load; timeout() { return 1; }; check_connectivity ) > "$T/conn3.out" 2>&1
chk "nenhum no: lista e avisa"       "grep -q 'sem resposta' $T/conn3.out && grep -q 'Nenhum servidor' $T/conn3.out"

rm -rf "$T"
echo "== includes: Server repetido em zabbix_agent2.d"
mkdir -p "$T/inc/zabbix_agent2.d"; echo "Server=1.2.3.4" > "$T/inc/zabbix_agent2.d/x.conf"; : > "$T/inc/zabbix_agent2.conf"
( load; AGENT_CONF="$T/inc/zabbix_agent2.conf"; check_includes ) > "$T/inc.out" 2>&1
chk "avisa Server em arquivo de Include" "grep -q x.conf $T/inc.out"
rm "$T/inc/zabbix_agent2.d/x.conf"
( load; AGENT_CONF="$T/inc/zabbix_agent2.conf"; check_includes ) > "$T/inc2.out" 2>&1
chk "sem Include repetido nao avisa" "! grep -q WARN $T/inc2.out"

echo "== --yes / --hostname"
chk "--hostname sem --yes falha" "! bash \"$R/install.sh\" --hostname=x >/dev/null 2>&1"
chk "--help lista --yes" "bash \"$R/install.sh\" --help | grep -q -- --yes"

echo "== troubleshoot (comandos simulados)"
ts() {  # $1 = versao instalada simulada
  ( load; export NZI_CONF="$T/ts.conf"; ZV="$1"
    detect_os() { OS=AlmaLinux; OS_VERSION=9; }; select_zabbix_version() { ZABBIX_VERSION=7.4; }
    systemctl() { [[ "${!#}" != zabbix-agent ]]; }   # Agent2 ativo, classico parado
    zabbix_agent2() { [[ "$1" == -V ]] && echo "zabbix_agent2 (Zabbix) ${ZV}.5"; return 0; }
    ss() { echo "LISTEN 0 4096 *:10050 *:*"; }; journalctl() { :; }; check_connectivity() { NZI_REACHABLE=1; }
    troubleshoot_agent; echo "RC=$?" )
}
printf "Server=%s
ServerActive=%s
Hostname=h1
" "$(source "$R/conf/config.sh"; echo "$ZABBIX_SERVER")" "$(source "$R/conf/config.sh"; echo "$ZABBIX_SERVER_ACTIVE")" > "$T/ts.conf"
ts 7.4 > "$T/ts1.out" 2>&1
chk "tudo certo: nenhum problema"       "grep -q RC=0 $T/ts1.out"
ts 6.0 > "$T/ts2.out" 2>&1
chk "versao errada: acusa problema"     "grep -q RC=1 $T/ts2.out && grep -q esperado $T/ts2.out"
sed -i "s/^Server=.*/Server=1.2.3.4/" "$T/ts.conf"; ts 7.4 > "$T/ts3.out" 2>&1
chk "Server errado: acusa problema"     "grep -q RC=1 $T/ts3.out"
chk "troubleshoot nao altera arquivo"   "grep -q ^Server=1.2.3.4 $T/ts.conf"

echo "== hostname validado"
( load; valid_hostname "web-01.cliente_x" && echo A; valid_hostname "a|b" || echo B; valid_hostname "$(printf "h
AllowKey=system.run[*]")" || echo C; valid_hostname "" || echo D ) > "$T/hn.out" 2>&1
chk "aceita hostname normal"           "grep -q A $T/hn.out"
chk "recusa | no hostname"             "grep -q B $T/hn.out"
chk "recusa quebra de linha (injecao)" "grep -q C $T/hn.out"
chk "recusa hostname vazio"            "grep -q D $T/hn.out"
chk "--hostname invalido falha"        "{ bash \"$R/install.sh\" --yes \"--hostname=a|b\"; true; } 2>&1 | grep -q \"Hostname inv\""

( load; check_connectivity() { NZI_REACHABLE=0; }; export NZI_CONF="$T/ts.conf"
  detect_os() { OS=Ubuntu; OS_VERSION=24.04; }; select_zabbix_version() { ZABBIX_VERSION=7.4; }
  systemctl() { [[ "${!#}" != zabbix-agent ]]; }; zabbix_agent2() { [[ "$1" == -V ]] && echo "x 7.4.5"; return 0; }
  ss() { echo "LISTEN 0 4096 *:10050 *:*"; }; journalctl() { :; }
  troubleshoot_agent; echo "RC=$?" ) > "$T/ts4.out" 2>&1
chk "sem servidor alcancavel: acusa problema" "grep -q RC=1 $T/ts4.out"
( load; LANG=C; LC_ALL=; LC_CTYPE=; separator ) > "$T/sep.out"
chk "separador ASCII sem UTF-8"           "grep -q ^=== $T/sep.out"
chk "separador tem 66 caracteres"         "[[ $(head -1 $T/sep.out | tr -d \"\\n\" | wc -c) -eq 66 ]]"
( load; LANG=C.UTF-8; LC_ALL=C.UTF-8; separator ) > "$T/sepu.out"
chk "separador UTF-8 inteiro (sem bytes cortados)" "[[ \$(head -1 $T/sepu.out) == \$(printf '═%.0s' {1..66}) ]]"

echo "== interface: quiet e resumo"
( load; NZI_LOG="$T/q.log"; quiet bash -c 'echo saida-do-pacote'; echo "RC=$?" ) > "$T/q.out" 2>&1
chk "quiet esconde a saida da tela"       "! grep -q saida-do-pacote $T/q.out && grep -q RC=0 $T/q.out"
chk "quiet grava a saida no log"          "grep -q saida-do-pacote $T/q.log"
( load; NZI_LOG="$T/q2.log"; quiet bash -c 'echo deu-ruim; exit 3'; echo "RC=$?" ) > "$T/q2.out" 2>&1
chk "quiet mostra o erro e devolve o codigo" "grep -q deu-ruim $T/q2.out && grep -q RC=3 $T/q2.out"
( load; NZI_LOG=/proc/nao-gravavel; quiet true; echo "RC=$?" ) > "$T/q3.out" 2>&1
chk "quiet sem log gravavel nao reclama"  "grep -qx RC=0 $T/q3.out"
( load; OS=Ubuntu; OS_VERSION=24.04; ZABBIX_VERSION=7.4; HOSTNAME_ZABBIX=srv1; ENTIDADE=nck; NZI_REACHABLE=1
  systemctl() { return 0; }; final_summary ) > "$T/fs.out" 2>&1
chk "resumo: concluido com cliente"       "grep -q 'Instalação concluída' $T/fs.out && grep -q 'código nck' $T/fs.out"
( load; OS=Ubuntu; OS_VERSION=24.04; ZABBIX_VERSION=7.4; HOSTNAME_ZABBIX=srv1; ENTIDADE=; NZI_REACHABLE=0
  systemctl() { return 0; }; final_summary ) > "$T/fs2.out" 2>&1
chk "resumo: sem conexao orienta a 10051" "grep -q 'SAÍDA TCP 10051' $T/fs2.out"

echo "----"; echo "PASS=$pass FAIL=$fail"; [[ $fail -eq 0 ]]
