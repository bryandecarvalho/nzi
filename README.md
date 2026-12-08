# Nevolus Zabbix Installer (NZI)

Automatize a instalação e configuração do **Zabbix Agent2** em distribuições Linux de forma simples, rápida e padronizada.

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

Clone o projeto:

```bash
git clone https://github.com/bryandecarvalho/nzi.git
```

Entre na pasta:

```bash
cd nzi
```

Dê permissão de execução:

```bash
chmod +x install.sh
```

Execute como root:

```bash
sudo ./install.sh
```

## Instalação automática (sem perguntas)

Servidor novo, do zero, em uma linha (como root):

```bash
git clone https://github.com/bryandecarvalho/nzi.git && bash nzi/install.sh --yes --entidade=<código>
```

Dentro da pasta `nzi`:

```bash
sudo ./install.sh --yes --entidade=nck                   # Hostname = hostname da máquina
sudo ./install.sh --yes --entidade=nck --hostname=web01  # Hostname definido
```

## Entidade (cliente) e autorregistro

O código da entidade é o do cliente no **NevolusNOC** (tela NZI). O agente envia
`HostMetadata=nzi linux entidade=<código>;` e o Zabbix, pelas actions que o NOC mantém:

- cria o host sozinho no grupo do cliente, com o template do sistema;
- sem código (ou código sem action), deixa o host em **"Aguardando cliente"**, para escolher o cliente pelo NOC.

Trocar ou corrigir a entidade de um servidor já instalado:

```bash
sudo ./install.sh --repair --entidade=nck
```

> O autorregistro usa a porta **10051** (saída do servidor para os nós Zabbix).

Faz a instalação completa sem nenhuma pergunta: repositório, Agent2, plugins, configuração
(DC1 + DC2), firewall, serviço e teste de conectividade. Depois, confira com
`sudo ./install.sh --troubleshoot`. Com `--entidade`, o host aparece sozinho no grupo do cliente no Zabbix.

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

# Reconfigurar um agente já instalado

Para apontar um agente existente para os servidores Zabbix atuais (DC1 + DC2), sem reinstalar:

```bash
# 1) Veja o que seria alterado (não altera nada)
sudo ./install.sh --reconfigure --dry-run

# 2) Aplique
sudo ./install.sh --reconfigure
```

O que o modo `--reconfigure` faz:

1. Detecta se o agente é o Agent2 ou o Agent clássico e qual arquivo ele usa
2. Faz backup do arquivo (`<arquivo>.bak.<data>`), preservando dono e permissões
3. Altera **somente** `Server` e `ServerActive` (o `Hostname` não é tocado)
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
5. Seleciona automaticamente a versão do Zabbix
6. Obtém o repositório adequado
7. Instala o repositório oficial
8. Instala o Zabbix Agent2
9. Instala os plugins oficiais (PostgreSQL, MongoDB e MSSQL; MySQL e Docker já vêm embutidos no Agent2)
10. Configura o Agent2
11. Configura o Firewall
12. Desativa o Zabbix Agent clássico, se existir
13. Habilita e inicia o serviço
14. Testa a conectividade e exibe o resumo da instalação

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

## Próximos

- TLS com PSK entre agente e servidor
- Migração para versão LTS do Zabbix (depende da versão dos servidores)

---

# Autor

**Bryan Carvalho**

Nevolus

---

# Status

🚧 Em desenvolvimento

Versão atual:

```
v1.4.1
```