# Nevolus Zabbix Installer (NZI)

Automatize a instalação e configuração do **Zabbix Agent2** em servidores **Linux e Windows** de forma simples, rápida e padronizada. Com o código do cliente, o servidor entra sozinho no Zabbix, já no grupo do cliente e com o template certo.

---

## Funcionalidades

- Instalação automática do Zabbix Agent2
- Configuração automática do Agent2
- Instalação dos plugins oficiais
- Configuração automática do Firewall
- Inicialização e habilitação do serviço
- Detecção automática do Sistema Operacional
- Detecção automática do Hostname
- Seleção automática da versão do Zabbix
- Catálogo centralizado de repositórios
- Estrutura modular para facilitar manutenção
- Lista única de servidores Zabbix (DC1 + DC2) em `conf/config.sh`
- Reconfiguração de agente já instalado (`--reconfigure`) com backup e reversão automática
- Modo `--dry-run` para ver o que seria alterado, sem alterar nada
- Teste de conectividade com os servidores Zabbix ao final
- Firewall liberando a porta 10050 apenas para os servidores Zabbix (também no `--reconfigure`)
- Instalação sem perguntas (`--yes`), para uso em lote (Ansible, SSH em vários servidores)
- Log de toda execução em `/var/log/nzi.log`
- Diagnóstico (`--troubleshoot`) e reparo (`--repair`) de agente com versão errada ou com erro
- Substitui o Zabbix Agent clássico, se existir (os dois usam a porta 10050)
- Aviso quando `Server`/`ServerActive` também aparece em `zabbix_agent2.d/*.conf`
- Código do cliente (`--entidade`) para o autorregistro: o host entra sozinho no grupo do cliente
- Instalador para Windows (`windows/install.ps1`)

---

## Sistemas Operacionais Suportados

| Sistema | Versão do Zabbix |
|---------|------------------|
| AlmaLinux 8 | 7.4 |
| AlmaLinux 9 | 7.4 |
| AlmaLinux 10 | 7.4 |
| Rocky Linux 8 | 7.4 |
| Rocky Linux 9 | 7.4 |
| Rocky Linux 10 | 7.4 |
| Red Hat Enterprise Linux 8 | 7.4 |
| Red Hat Enterprise Linux 9 | 7.4 |
| Red Hat Enterprise Linux 10 | 7.4 |
| Oracle Linux 8 | 7.4 |
| Oracle Linux 9 | 7.4 |
| CloudLinux 7 | 6.0 LTS |
| CloudLinux 8 | 7.4 |
| CloudLinux 9 | 7.4 |
| CentOS 7 | 6.0 LTS |
| Ubuntu 22.04 | 7.4 |
| Ubuntu 24.04 | 7.4 |
| Ubuntu 26.04 | 7.4 |
| Debian 11 | 7.4 |
| Debian 12 | 7.4 |
| Debian 13 | 7.4 |

---

# Estrutura do Projeto

```
nzi
├── conf
│   ├── config.sh
│   └── repos.sh
│
├── lib
│   ├── banner.sh
│   ├── colors.sh
│   ├── configure.sh
│   ├── connectivity.sh
│   ├── firewall.sh
│   ├── functions.sh
│   ├── installer.sh
│   ├── maintenance.sh
│   ├── menus.sh
│   ├── plugins.sh
│   ├── service.sh
│   └── summary.sh
│
├── tests
│   ├── run_tests.sh   (testes locais, sem tocar em servidor)
│   └── e2e.sh         (instalação real em contêiner, usada pelo CI)
│
├── .github/workflows/ci.yml
├── install.sh
├── LICENSE
└── README.md
```

---

# Como utilizar

## Baixar (pacote, sem git)

O pacote fica espelhado no web do Zabbix, em `https://monitoramento.centralserver.com.br/nzi/`
(`nzi.tar.gz`, `nzi.zip`, `SHA256SUMS` e `VERSION`). É o único caminho do web aberto fora da VPN.
A linha pronta de cada cliente está no NOC → Administração → Autorregistro NZI (botões Copiar).

Servidor novo, do zero, em uma linha (como root; troque `nck` pelo código do cliente):

```bash
curl -fsSL https://monitoramento.centralserver.com.br/nzi/nzi.tar.gz | tar xz && bash nzi/install.sh --yes --entidade=nck
```

Windows (PowerShell como Administrador):

```powershell
Invoke-WebRequest https://monitoramento.centralserver.com.br/nzi/nzi.zip -OutFile nzi.zip -UseBasicParsing
Expand-Archive nzi.zip -DestinationPath . -Force
powershell -ExecutionPolicy Bypass -File .\nzi\windows\install.ps1 -Entidade nck
```

Como o espelho funciona:

- Cada versão é publicada em [Releases](https://github.com/bryandecarvalho/nzi/releases) (origem e cópia).
- Nos 4 nós web, `/usr/local/bin/nzi-mirror` (cron `/etc/cron.d/nzi-mirror`, minuto 23 de cada hora) baixa a
  última release, confere o `SHA256SUMS` e troca os arquivos em `/var/www/nzi` (log em `/var/log/nzi-mirror.log`).
  Para publicar na hora: `nzi-mirror` em cada nó.
- Apache: `/etc/httpd/conf.d/nzi.conf` (`Alias /nzi`, só estáticos, sem listagem).
- HAProxy (4 nós): `acl nzi_pkg` libera só esses 4 arquivos, com GET/HEAD, para qualquer origem. O resto do web segue restrito à VPN.

Direto do GitHub (se o espelho estiver fora), versão fixa conferindo o hash:

```bash
V=v1.6.0
curl -fsSLO https://github.com/bryandecarvalho/nzi/releases/download/$V/nzi.tar.gz
curl -fsSLO https://github.com/bryandecarvalho/nzi/releases/download/$V/SHA256SUMS
sha256sum --ignore-missing -c SHA256SUMS && tar xzf nzi.tar.gz && cd nzi
```

Para publicar uma versão: atualize `SCRIPT_VERSION`, `VERSION` e `CHANGELOG.md`, e envie a tag
(`git tag v1.6.0 && git push origin v1.6.0`). O workflow `release.yml` testa, empacota e publica;
o espelho pega a nova versão em até 1 hora.

## Pelo git (desenvolvimento)

```bash
git clone https://github.com/bryandecarvalho/nzi.git
cd nzi
sudo ./install.sh
```

## Instalação automática (sem perguntas)

Dentro da pasta `nzi`:

```bash
sudo ./install.sh --yes --entidade=nck                  # recomendado: já com o código do cliente
sudo ./install.sh --yes                                 # Hostname = hostname da máquina; host vai para "Aguardando cliente"
sudo ./install.sh --yes --entidade=nck --hostname=web01 # Hostname definido
```

Faz a instalação completa sem nenhuma pergunta: repositório, Agent2, plugins, configuração
(DC1 + DC2), firewall, serviço e teste de conectividade. Depois, confira com
`sudo ./install.sh --troubleshoot`. O host entra sozinho no Zabbix (autorregistro), no grupo do
cliente; sem `--entidade`, em "Aguardando cliente".

Interativo, já com o código do cliente (sem a pergunta no menu):

```bash
sudo ./install.sh --entidade=nck
```

## Diagnóstico e reparo

```bash
sudo ./install.sh --troubleshoot             # só verifica, não altera nada
sudo ./install.sh --repair                   # corrige
sudo ./install.sh --repair --hostname=web01  # corrige e troca o Hostname
```

O `--troubleshoot` verifica:

- versão do Agent2 instalada x versão esperada para o sistema
- Zabbix Agent clássico rodando (disputa a porta 10050)
- serviço em execução e habilitado na inicialização
- `Server`/`ServerActive` apontando para DC1 + DC2 e `Hostname` definido
- arquivo válido (`zabbix_agent2 -T`) e `Server` repetido em `zabbix_agent2.d/*.conf`
- porta 10050 escutando, conectividade com os servidores e últimos erros do journal

Termina com código 1 se achar problema (útil em lote).

O `--repair`:

1. Guarda o Hostname atual (do Agent2 ou do agente clássico)
2. Se a versão instalada for outra, faz backup do `zabbix_agent2.conf` e troca pela versão certa;
   se for a mesma, reinstala o pacote
3. Reaplica repositório, plugins, configuração, firewall e serviço (desativando o agente clássico)
4. Roda o diagnóstico no final

> UserParameters personalizados do arquivo antigo ficam no backup (`zabbix_agent2.conf.bak.<data>`).

As duas opções também aparecem no menu da instalação interativa.

## Log

Toda execução (instalação e `--reconfigure`) é gravada em `/var/log/nzi.log`, além de aparecer na tela.

---

# Código do cliente (`--entidade`)

Cada cliente tem um código curto (ex.: `nck`, `oab-ba`), cadastrado no **NOC → Administração → Autorregistro NZI**. Na instalação o código vai para o agente e o Zabbix faz o resto:

| Instalado com | O host entra em | Template |
|---|---|---|
| `--entidade=nck` | grupo do cliente dono do código `nck` | pelo sistema: **Linux - CloudOps agent v1** ou **Windows - CloudOps Zabbix Agent** |
| sem código (Enter no menu) | **Aguardando cliente** (alguém do NOC move depois) | pelo sistema |

- Formato: de 2 a 32 caracteres, letras minúsculas, números e hífen. Maiúsculas viram minúsculas.
- Sem `--entidade`, o instalador pergunta no menu (pode deixar em branco).
- O agente envia `HostMetadata=nzi so=linux entidade=nck;` (Windows: `so=windows`). O `;` no fim evita que `nck` case com `nckx`.
- O NZI não guarda a lista de clientes: só confere o formato. Código que não existe no NOC deixa o host sem grupo de cliente; confira o código antes.
- Para trocar o cliente de um agente já instalado: `sudo ./install.sh --reconfigure --entidade=novo-codigo`. Sem `--entidade`, o `--reconfigure` mantém o código atual.

Requisitos de rede no servidor do cliente: **saída** TCP 10051 para os servidores Zabbix (autorregistro) e **entrada** TCP 10050 vinda deles (coleta). Detalhes em [docs/AUTORREGISTRO.md](docs/AUTORREGISTRO.md).

---

# Windows

Instalador em `windows/install.ps1` (PowerShell 5.1+, como Administrador). Baixa o MSI oficial do Zabbix Agent2 7.4.16 (assinatura conferida), grava `Server`/`ServerActive`/`Hostname`/`HostMetadata`, libera a porta 10050 no Firewall do Windows só para os 4 servidores Zabbix e testa a 10051.

```powershell
# Simular (não altera nada)
.\install.ps1 -Entidade nck -DryRun

# Instalar
.\install.ps1 -Entidade nck

# Hostname próprio e PSK de autorregistro (a chave nunca vai para o repositório)
.\install.ps1 -Entidade nck -HostName srv01.cliente.com.br -PskIdentity nzi-autoreg -PskFile C:\temp\nzi.psk

# Diagnóstico (não altera nada; termina com código 1 se achar problema)
.\install.ps1 -Troubleshoot

# Reparo: versão, configuração, firewall e serviço (mantém Hostname e código do cliente)
.\install.ps1 -Repair
```

O `-Troubleshoot` confere: versão do Agent2, agente clássico, serviço (rodando e automático),
`Server`/`ServerActive`, `Hostname`, `HostMetadata` no padrão do NZI, porta 10050 escutando,
regra de firewall (avisa se estiver aberta para qualquer origem), conexão na 10051 e últimos erros do log.

- Se o Agent2 já estiver na versão 7.4.16, só a configuração é reaplicada (`-Force` reinstala).
- Se existir o agente clássico (`Zabbix Agent`), o instalador para: os dois usam a porta 10050.
- Backup do `zabbix_agent2.conf` antes de alterar; se o serviço não voltar, o backup é restaurado.

O `HostMetadata` segue o mesmo padrão do Linux: `nzi so=windows entidade=<código>;` (Linux: `nzi so=linux ...`). Ver [docs/AUTORREGISTRO.md](docs/AUTORREGISTRO.md).

---

# Reconfigurar um agente já instalado

Para apontar um agente existente para os servidores Zabbix atuais (DC1 + DC2), sem reinstalar:

```bash
# 1) Veja o que seria alterado (não altera nada)
sudo ./install.sh --reconfigure --dry-run

# 2) Aplique
sudo ./install.sh --reconfigure

# Trocar (ou definir) o código do cliente
sudo ./install.sh --reconfigure --entidade=nck
```

O que o modo `--reconfigure` faz:

1. Detecta se o agente é o Agent2 ou o Agent clássico e qual arquivo ele usa
2. Faz backup do arquivo (`<arquivo>.bak.<data>`), preservando dono e permissões
3. Altera `Server` e `ServerActive`; com `--entidade`, também o código do cliente no `HostMetadata` (o `Hostname` não é tocado)
4. Reinicia o serviço
5. Se o serviço não voltar, **restaura o backup sozinho**
6. Libera a porta 10050 no firewall para todos os servidores (DC1 + DC2)
7. Testa a conectividade com os servidores Zabbix

Rodar novamente é seguro: se o agente já estiver correto, nada é alterado.

---

# Servidores Zabbix

Os servidores ficam em uma lista única em `conf/config.sh`:

```bash
readonly ZABBIX_NODES=(
    "177.101.144.42"    # DC1 - zabbixweb-node1
    "177.101.144.43"    # DC1 - zabbixweb-node2
    "177.101.156.68"    # DC2 - dc2-zabbixweb-node1
    "177.101.156.69"    # DC2 - dc2-zabbixweb-node2
)
```

A partir dela o NZI monta:

| Parâmetro | Formato | Motivo |
|-----------|---------|--------|
| `Server` | separado por **vírgula** | checks passivos |
| `ServerActive` | separado por **ponto e vírgula** | nós de um mesmo cluster HA; com vírgula o agente trataria cada nó como um servidor independente e enviaria dados em dobro |

Para adicionar ou remover um servidor, altere apenas a lista.

> **Atenção (AWS):** o NZI não altera o Security Group. Libere a porta `10050/tcp` dos IPs dos servidores Zabbix no console da AWS.

---

# Segurança

O que o NZI faz:

- Baixa o repositório só de `repo.zabbix.com`, por HTTPS; nada roda com `curl | bash`.
- Libera a porta 10050 no firewall **apenas para os IPs dos servidores Zabbix**.
- Avisa (instalação e `--troubleshoot`) quando a porta já está aberta para qualquer origem.
- Valida o Hostname: só letras, números, `.`, espaço, `_` e `-`.
- Faz backup do arquivo antes de alterar e mantém dono e permissões.
- Não guarda senha nem chave; `system.run` continua desligado (padrão do Agent2).

Pontos de atenção:

- **Sem criptografia agente ↔ servidor:** o tráfego vai em texto puro; a proteção é a lista de IPs
  em `Server=`. Para criptografar, configure TLS com PSK no agente e no host do Zabbix.
- **IPs dos servidores Zabbix** estão em `conf/config.sh`: mantenha o repositório privado.
- Backups `zabbix_agent2.conf.bak.<data>` ficam em `/etc/zabbix` e não são apagados automaticamente.

---

# Fluxo de Instalação

O NZI executa automaticamente as seguintes etapas:

1. Detecta o Sistema Operacional
2. Detecta a versão do Sistema
3. Detecta o Hostname
4. Permite alterar o Hostname (opcional)
5. Pergunta o código do cliente (se não veio `--entidade`; pode ficar em branco)
6. Seleciona automaticamente a versão do Zabbix
7. Obtém o repositório adequado
8. Instala o repositório oficial
9. Instala o Zabbix Agent2
10. Instala os plugins oficiais (PostgreSQL, MongoDB e MSSQL; MySQL e Docker já vêm embutidos no Agent2)
11. Configura o Agent2 (Server, ServerActive, Hostname e HostMetadata)
12. Configura o Firewall
13. Desativa o Zabbix Agent clássico, se existir
14. Habilita e inicia o serviço
15. Testa a conectividade e exibe o resumo da instalação

---

# Arquitetura

O projeto é dividido em módulos independentes.

| Arquivo | Responsabilidade |
|----------|------------------|
| config.sh | Configurações gerais |
| repos.sh | Catálogo de repositórios oficiais |
| menus.sh | Menus e interação com usuário |
| installer.sh | Instalação do Agent2 |
| configure.sh | Configuração do Agent2 |
| plugins.sh | Instalação dos plugins |
| firewall.sh | Configuração do Firewall |
| service.sh | Inicialização do serviço |
| connectivity.sh | Teste de conectividade com os servidores |
| maintenance.sh | Diagnóstico (`--troubleshoot`) e reparo (`--repair`) |
| summary.sh | Resumo da instalação |

---

# Testes

```bash
bash tests/run_tests.sh     # testes locais (não toca em servidor)
```

A cada push o GitHub Actions roda o `shellcheck`, os testes locais e uma
instalação real em contêineres AlmaLinux 9, Rocky 9, Ubuntu 24.04 e Debian 12
(`tests/e2e.sh`). O contêiner não tem systemd: serviço e firewall ficam de fora
desse teste.

---

# Repositórios

O NZI utiliza apenas os repositórios oficiais do Zabbix.

Todos os links ficam centralizados em:

```
conf/repos.sh
```

Isso facilita futuras atualizações de versões e inclusão de novos sistemas operacionais.

---

# Roadmap

## Feito

- v1.0.0: instalação e configuração automáticas, plugins, firewall, detecção do sistema e do hostname
- v1.1.0: `--reconfigure` / `--dry-run`, DC2, teste de conectividade, firewall por origem
- v1.2.0: Debian 13 / Ubuntu 26.04, firewall no `--reconfigure`, substituição do agente clássico, correções de plugins
- v1.3.0: `--yes` / `--hostname`, log em `/var/log/nzi.log`, CI com instalação real em contêiner
- v1.4.0: `--troubleshoot` e `--repair`
- v1.4.1: validação do Hostname, aviso de porta aberta para todos, seção Segurança
- v1.5.0: código do cliente (`--entidade`) e autorregistro por cliente, `HostMetadata` com o sistema (`so=linux` / `so=windows`), instalador Windows (`windows/install.ps1`)
- v1.5.1: correções 1.4.1 e 1.4.2 (Hostname validado, aviso de porta aberta, diagnóstico da 10051)
- v1.6.0: pacote da release (`nzi.tar.gz` / `nzi.zip` + `SHA256SUMS`, instalação sem git), `-Troubleshoot` e `-Repair` no Windows
- v1.7.0: interface do instalador (etapas numeradas, saída dos pacotes no log, resumo com próximos passos)
- v1.7.1: teste de conexão mostra só o nó ativo; nós em standby não aparecem mais como falha

## Próximos

- TLS com PSK entre agente e servidor
- Migração para versão LTS do Zabbix (depende da versão dos servidores)
- PSK no autorregistro (`--psk-file`)

---

# Autor

**Bryan Carvalho**

Nevolus

---

# Status

🚧 Em desenvolvimento

Versão atual:

```
v1.7.1
```