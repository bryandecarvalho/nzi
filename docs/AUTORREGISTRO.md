# Autorregistro no Zabbix (agentes instalados pelo NZI)

O NZI grava no agente:

```
Hostname=<hostname escolhido na instalação>
HostMetadata=nzi so=<linux|windows> entidade=<código>;     # sem código: "nzi so=<linux|windows>"
```

Ao subir, o agente procura o servidor Zabbix ativo na porta **10051**. Se ainda não existe host com aquele `Hostname`, o Zabbix dispara o autorregistro e executa **todas** as actions cujas condições casam com o `HostMetadata`.

## Actions (Alertas → Ações → Ações de autorregistro)

| Action | Condição (Host metadata) | Operações | Quem mantém |
|---|---|---|---|
| **NZI - cliente `<código>`** (uma por cliente) | contém `entidade=<código>;` | cria o host, adiciona ao **grupo do cliente** | o **NOC** (Administração → Autorregistro NZI) |
| **NZI - Linux (template)** | contém `nzi` **e** contém `so=linux` | cria o host, vincula **Linux - CloudOps agent v1**, inventário automático | manual |
| **NZI - Windows (template)** | contém `nzi` **e** contém `so=windows` | cria o host, vincula **Windows - CloudOps Zabbix Agent**, inventário automático | manual |
| **NZI - reserva (sem entidade)** | contém `nzi` **e não contém** `entidade=` | cria o host, adiciona ao grupo **Aguardando cliente** | manual |

Exemplos:

- `nzi so=linux entidade=nck;` → grupo da NCK + template Linux.
- `nzi so=windows` → grupo **Aguardando cliente** + template Windows.

Cliente e sistema ficam em actions separadas: cada cliente tem **uma** action só, e mudar um template muda uma action, não todas.

## Rotina do NOC

1. Cadastre o código do cliente no **NOC → Administração → Autorregistro NZI**. O NOC cria a action `NZI - cliente <código>` no Zabbix (e apaga/recria se o código mudar).
2. O técnico instala com o código: `sudo ./install.sh --entidade=<código>` ou `.\install.ps1 -Entidade <código>`.
3. Em 1 a 2 minutos o host aparece no grupo do cliente.
4. Quem foi instalado sem código aparece na mesma tela do NOC, em **Aguardando cliente**; mova para o grupo do cliente no Zabbix.
5. "Sincronizar tudo" (ou `php artisan noc:nzi-sync`) recria actions que sumiram e apaga as de códigos removidos.

A tela **Hosts → Adicionar host** do NOC continua servindo para cadastrar antes da instalação ou servidores sem o NZI. Se o host já existir com o mesmo `Hostname`, o autorregistro não duplica.

## Rede (servidor do cliente)

| Sentido | Porta | Para quê |
|---|---|---|
| saída → servidores Zabbix | TCP **10051** | autorregistro (e checks ativos) |
| entrada ← servidores Zabbix | TCP **10050** | coleta: os templates CloudOps usam checks **passivos** |

No HA do Zabbix só o nó **ativo** escuta a 10051; os outros aparecem fechados, e isso é normal. O agente tenta a lista `ServerActive` até achar o ativo.

## Segurança

Hoje o autorregistro está **sem PSK**: qualquer máquina que alcance a 10051 e envie `nzi` vira host (em "Aguardando cliente", ou no grupo de um cliente se acertar um código). Para fechar:

- ligar a PSK em **Administração → Geral → Autorregistro** (precisa de Super admin);
- instalar com a mesma PSK no agente (Windows: `-PskIdentity` e `-PskFile`; Linux: próxima versão).
