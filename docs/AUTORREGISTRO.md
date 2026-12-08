# Autorregistro no Zabbix (agentes instalados pelo NZI)

O NZI grava no agente:

```
Hostname=<hostname escolhido na instalação>
HostMetadata=nzi Linux
```

Ao subir, o agente faz checks ativos nos servidores Zabbix (porta 10051). Se ainda não existe host com aquele `Hostname`, o Zabbix dispara o evento de autorregistro. Uma action com a condição abaixo cria o host sozinho.

## Configuração (uma vez só, no frontend do Zabbix 7.4)

**Alertas → Ações → Ações de autorregistro → Criar ação**

| Campo | Valor |
|---|---|
| Nome | `NZI - autorregistro Linux` |
| Condição | **Host metadata** *contém* `nzi` |

**Operações:**

1. **Adicionar host**
2. **Adicionar aos grupos de hosts:** `Aguardando cliente` (crie o grupo antes). Assim o host novo não cai direto em um cliente sem alguém conferir.
3. **Associar a templates:** `Linux by Zabbix agent active`. Os checks ativos funcionam mesmo com o firewall do servidor fechado.
4. (Opcional) **Definir modo de inventário:** Automático.

## Rotina do NOC

1. O técnico instala com o NZI.
2. Em até 1 a 2 minutos o host aparece no grupo **Aguardando cliente**.
3. O NOC move o host para o grupo do cliente (no Zabbix ou, quando existir, pelo NOC).

A tela **Hosts → Adicionar host** do NOC continua servindo para cadastrar antes da instalação ou servidores sem o NZI. Se o host já existir com o mesmo `Hostname`, o autorregistro não duplica: ele só aplica as operações da action no host existente.

## Segurança

Qualquer máquina que alcance a porta 10051 e envie `HostMetadata` com `nzi` vira host. Para fechar isso:

- **Mais simples:** liberar a 10051 só para os IPs/redes de clientes (já é o caso se o firewall do Zabbix estiver restrito).
- **Mais forte:** usar PSK no autorregistro (**Administração → Geral → Autorregistro → criptografia PSK**) e gravar a mesma PSK no agente (`TLSConnect`/`TLSAccept`/`TLSPSKIdentity`/`TLSPSKFile`). Isso pode entrar numa versão futura do NZI.
