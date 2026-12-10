# Padrão Obrigatório de Comentários Didáticos (TIA Portal V19)

Esta Skill é voltada para **eletricistas, técnicos, engenheiros e estudantes de automação industrial**. Todo código, tag, bloco, variável e degrau Ladder gerado ou editado pelo Agente de IA **DEVE ser 100% comentado de forma clara, técnica e didática** (em Português, salvo se o usuário pedir outro idioma).

> **Regra de Bloqueio Automático:** Tanto o `Convert-JsonToLadXml.ps1` quanto o `TiaOpennessCli.exe` (`sync-tags`, `import-xml`, `import-source`) **rejeitam com erro** qualquer bloco sem título/comentário, qualquer Network sem título/comentário ou qualquer variável/tag sem comentário!

---

## 1. Comentários em Tabelas de Tags (`PlcTagTable`) e Constantes

Toda Tag física (`%I`, `%Q`, `%IW`, `%QW`) ou de memória (`%M`) e toda Constante de Usuário deve explicar:
1. **O que é o dispositivo físico no campo/painel** (ex: Botoeira S1, Contator K1, Sensor Indutivo B2, Transmissor de Nível LT-01).
2. **O significado elétrico dos níveis lógicos `1` e `0`** — essencial em segurança industrial onde botões de emergência, botoeiras Desliga e relés térmicos usam contatos físicos **NF (Normalmente Fechados)**:
   - Ruim: `"Emergência"` (ambíguo: `1` significa emergência acionada ou sistema normal?)
   - **Correto:** `"Botão de Emergência S0 do painel (Contato físico NF: 1 = Normal/Seguro, 0 = Emergência acionada)"`
   - **Correto (Analógica):** `"Transmissor de Pressão PT-101 (4..20mA -> 0..27648 equivale a 0.0..10.0 bar)"`

### Formato JSON para `TiaOpennessCli.exe sync-tags`:
```json
{
  "tableName": "IO_Painel_Principal",
  "tags": [
    {
      "name": "I_EmergenciaOk",
      "dataType": "Bool",
      "address": "%I0.0",
      "comment": "Botao de emergencia S0 no painel (Contato NF fisico: 1 = Normal/Seguro, 0 = Emergencia pressionada)"
    },
    {
      "name": "I_ReleTermicoM1",
      "dataType": "Bool",
      "address": "%I0.1",
      "comment": "Contato auxiliar 95-96 do rele termico FT1 do Motor M1 (1 = Sem sobrecarga, 0 = Termico desarmado)"
    },
    {
      "name": "Q_ContatorM1",
      "dataType": "Bool",
      "address": "%Q0.0",
      "comment": "Bobina A1-A2 do contator principal K1 de acionamento do Motor M1 (1 = Liga motor)"
    }
  ],
  "constants": [
    {
      "name": "NIVEL_MAX_ALARME",
      "dataType": "Real",
      "value": "85.0",
      "comment": "Limite superior de nivel do tanque (%) para disparo de alarme sonoro"
    }
  ]
}
```

---

## 2. Comentários de Blocos (`OB`, `FB`, `FC`, `DB`)

Todo bloco deve possuir:
- **`Title` (Título curto, 1 linha):** resumo direto da função do bloco (ex: `"FB_PartidaEstrelaTriangulo - Comando e Temporização Y-Δ"`).
- **`Comment` (Cabeçalho detalhado):** explica o objetivo do bloco, pré-condições de segurança, funcionamento resumido e onde ele é aplicado.

---

## 3. Comentários em Todas as Variáveis de Interface (`Input`, `Output`, `InOut`, `Static`, `Temp`) e `DB`/`UDT`

- Use prefixos claros que facilitem a leitura pelo aluno/eletricista no Ladder:
  - `i_` para `Input` (ex: `i_bBotaoLiga`, `i_rSetpointTemp`, `i_tTempoAtraso`)
  - `q_` para `Output` (ex: `q_bContatorK1`, `q_bFalhaAtiva`, `q_rSaidaValvula`)
  - `iq_` para `InOut`
  - `stat_` para `Static` em FBs (ex: `stat_tonPartida`, `stat_bPassoAtivo`)
  - `tmp_` para `Temp` (ex: `tmp_rValorNormalizado`)
- **Nenhuma variável pode ficar com comentário vazio**, incluindo instâncias `TON_TIME`, `CTU_INT` e variáveis temporárias `Temp`!

---

## 4. Comentários nas Networks (Degraus) de Ladder (LAD)

Para eletricistas, cada **Network** é equivalente a uma linha de esquema elétrico de comando:
- **Uma função clara por Network:** nunca amontoe lógicas sem relação na mesma Network. Divida em Networks bem nomeadas (ex: *Network 1: Condições de Segurança e Intertravamentos*, *Network 2: Comando com Selo do Contator K1*, *Network 3: Temporização*, *Network 4: Sinalização de Painel*).
- **`Title` da Network:** identifica imediatamente o papel daquele degrau (ex: `"Network 1: Comando do Contator K1 com Selo e Proteção Térmica"`).
- **`Comment` da Network:** explica **como a corrente lógica flui** naquele degrau (por que determinado contato é NA `---| |---` ou NF `---|/|---`, o que faz o ramo em paralelo de selo, quando a bobina liga e quando desliga).

---

## 5. Sincronização Multilíngue Automática (`pt-BR` / `en-US`)

Projetos no TIA Portal V19 podem ter como idioma ativo `pt-BR`, `en-US` ou ambos. O `TiaOpennessCli.exe` ativa automaticamente `pt-BR` quando disponível e **replica todos os títulos e comentários para todos os idiomas ativos do projeto** durante `sync-tags` e `import-xml`, garantindo que nenhum aluno veja comentários em branco independentemente do idioma da instalação do TIA Portal dele.
