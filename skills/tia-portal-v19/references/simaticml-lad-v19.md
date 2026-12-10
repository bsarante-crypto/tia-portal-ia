# Guia Completo de Programação Ladder (LAD) no TIA Portal V19

O TIA Portal V19 importa e exporta blocos gráficos em **Ladder (LAD)** através do formato XML **SimaticML V19** (`Interface/v5` + `FlgNet/v5`).

Para eliminar erros manuais de `UId` e fios (`<Wires>`), esta Skill oferece **dois caminhos**:
1. **Gerador Declarativo JSON → XML (`Convert-JsonToLadXml.ps1`)** *(Recomendado para criar novos `OB`, `FB`, `FC` e `InstanceDB` em LAD)*.
2. **SimaticML V19 XML Direto (`export-xml` / `import-xml`)** *(Ideal para inspecionar, comentar ou editar blocos Ladder já existentes no projeto do aluno, ou usar instruções avançadas)*.

---

## 1. Criando Blocos Ladder via `Convert-JsonToLadXml.ps1`

### Comando de Geração e Importação
```powershell
$skillDir = "$env:USERPROFILE\.gemini\config\plugins\tia-portal-v19\skills\tia-portal-v19"

# 1. Converte o JSON comentado em SimaticML V19 XML
& "$skillDir\scripts\Convert-JsonToLadXml.ps1" -JsonPath ".\meu_bloco.json" -OutXmlPath ".\meu_bloco.xml"

# 2. Importa no projeto TIA Portal V19 (aberto ou fechado)
& "$skillDir\scripts\bin\TiaOpennessCli.exe" import-xml --project "C:\caminho\Projeto.ap19" --device "PLC_1" --file ".\meu_bloco.xml" --save
```

### Estrutura Geral do JSON
```json
{
  "blockType": "FB",
  "name": "FB_ControleBomba",
  "number": 1,
  "autoNumber": true,
  "title": "Controle Automatico/Manual de Bomba Hidraulica",
  "comment": "Realiza o acionamento da bomba em modo manual (botoeiras com selo) ou automatico (boia de nivel), com protecao termica.",
  "interface": {
    "input": [
      { "name": "i_bTermicoOk", "dataType": "Bool", "comment": "Rele termico FT1 (1 = Normal, 0 = Sobrecarga)" }
    ],
    "output": [
      { "name": "q_bBomba", "dataType": "Bool", "comment": "Saida para contator K1 da bomba" }
    ],
    "inOut": [],
    "static": [
      { "name": "stat_tonAtraso", "dataType": "TON_TIME", "comment": "Temporizador multi-instance para retardo de partida" }
    ],
    "temp": [],
    "constant": []
  },
  "networks": [
    {
      "title": "Network 1: ...",
      "comment": "Explicacao didatica completa do degrau...",
      "conditions": [ ... ],
      "outputs": [ ... ]
    }
  ]
}
```
- Para **`OB`** (ex: `Main` OB1): use `"blockType": "OB"`, `"name": "Main"`, `"number": 1`, `"autoNumber": false`, `"secondaryType": "ProgramCycle"`.
- Para **`FC`**: use `"blockType": "FC"` (opcional `"returnType": "Void"`). Não possui seção `static`.
- Para **`InstanceDB`** (banco de instância de um `FB` chamado no `OB1`):
  ```json
  {
    "blockType": "InstanceDB",
    "name": "DB_MotorM1",
    "instanceOfName": "FB_PartidaDiretaSelo",
    "autoNumber": true,
    "title": "Dados de Instancia do Motor M1",
    "comment": "Armazena a memoria estatica e temporizadores da partida direta do Motor M1."
  }
  ```

### Regras de Operandos (`tag`, `in`, `out`, `instance`)
- **Variável local da interface do bloco:** preceder com `#` (ex: `"#i_bBotaoLiga"`, `"#stat_tonAtraso"`, `"#stDados.bAtivo"`).
- **Tag Global da tabela do CLP:** escrever o nome simbólico sem `#` (ex: `"I_BotaoLiga"`, `"Q_ContatorK1"`).
- **Variável dentro de Global DB:** usar ponto `.` (ex: `"DB_Processo.rTemperaturaAtual"`).
- **Constantes tipadas e literais:** `"T#5s"`, `"T#500ms"`, `"TRUE"`, `"FALSE"`, `"0"`, `"27648"`, `"100.0"`.

---

## 2. Catálogo de Condições (`conditions`) no JSON Ladder

Os itens da lista `conditions` ficam **em série** por padrão. Se `conditions` for `[]` (vazio), a caixa/saída é ligada diretamente ao barramento esquerdo (`<Powerrail />`)!

| Tipo (`type`) | Símbolo Ladder | Exemplo JSON |
| :--- | :--- | :--- |
| **`NO`** | `---\| \|---` (Contato NA) | `{ "type": "NO", "tag": "#i_bLiga" }` |
| **`NC`** | `---\|/\|---` (Contato NF) | `{ "type": "NC", "tag": "#i_bEmergencia" }` |
| **`P`** | `---\|P\|---` (Borda de Subida) | `{ "type": "P", "tag": "I_Pulso", "edgeTag": "#stat_bAuxBorda" }` |
| **`N`** | `---\|N\|---` (Borda de Descida) | `{ "type": "N", "tag": "I_Sensor", "edgeTag": "#stat_bAuxDescida" }` |
| **`compare`** | Comparador (`Eq`, `Ne`, `Gt`, `Ge`, `Lt`, `Le`) | `{ "type": "compare", "op": "Ge", "dataType": "Real", "in1": "MD_Temp", "in2": "75.0" }` |
| **`parallel`** | Ramo em Paralelo (**Selo / OU**) | `{ "type": "parallel", "branches": [ { "type": "NO", "tag": "#i_bLiga" }, { "type": "NO", "tag": "#q_bContator" } ] }` |
| **`series`** | Sequência dentro de um ramo paralelo | `{ "type": "series", "items": [ { "type": "NO", "tag": "M_Auto" }, { "type": "NO", "tag": "I_Boia" } ] }` |

> **Exemplo de Ramo Paralelo Composto (Manual com Selo OU Automático por Boia):**
> ```json
> {
>   "type": "parallel",
>   "branches": [
>     {
>       "type": "series",
>       "items": [
>         { "type": "NC", "tag": "I_ChaveAuto" },
>         {
>           "type": "parallel",
>           "branches": [
>             { "type": "NO", "tag": "I_BotaoLigaManual" },
>             { "type": "NO", "tag": "Q_Bomba" }
>           ]
>         }
>       ]
>     },
>     {
>       "type": "series",
>       "items": [
>         { "type": "NO", "tag": "I_ChaveAuto" },
>         { "type": "NO", "tag": "I_BoiaNivelBaixo" }
>       ]
>     }
>   ]
> }
> ```

---

## 3. Catálogo de Saídas e Caixas (`outputs`) no JSON Ladder

| Tipo (`type`) | Função Ladder | Exemplo JSON |
| :--- | :--- | :--- |
| **`coil`** | Bobina comum `-( )-` | `{ "type": "coil", "tag": "#q_bContatorK1" }` |
| **`negcoil`** | Bobina negada `-(/)-` | `{ "type": "negcoil", "tag": "Q_Freio" }` |
| **`set`** | Bobina Set / Retenção `-(S)-` | `{ "type": "set", "tag": "M_CicloAtivo" }` |
| **`reset`** | Bobina Reset `-(R)-` | `{ "type": "reset", "tag": "M_CicloAtivo" }` |
| **`ton` / `tof` / `tp`** | Temporizador IEC (`TON_TIME`, `TOF_TIME`, `TP_TIME` na seção `static` do FB ou nome de DB IEC_TIMER) | `{ "type": "ton", "instance": "#stat_tonPartida", "pt": "T#5s", "etTag": "#tmp_tDecorrido", "qCoilTag": "#q_bTempoOk" }` *(campos `etTag` e `qCoilTag` são opcionais)* |
| **`ctu`** | Contador crescente IEC (`CTU_INT`) | `{ "type": "ctu", "instance": "#stat_ctuPecas", "pv": "100", "resetTag": "#i_bReset", "cvTag": "#q_iContagem", "qCoilTag": "#q_bLotePronto" }` |
| **`move`** | Caixa `MOVE` | `{ "type": "move", "dataType": "Int", "in": "0", "out": "MW_Passo" }` |
| **`add`/`sub`/`mul`/`div`** | Matemática (`Int`, `DInt`, `Real`) | `{ "type": "add", "dataType": "Real", "in1": "MD_A", "in2": "10.0", "out": "MD_Soma" }` |
| **`norm_x`** | Normaliza entrada analógica `0..27648` → `0.0..1.0` | `{ "type": "norm_x", "srcType": "Int", "destType": "Real", "min": "0", "value": "IW64_Nivel", "max": "27648", "out": "#tmp_rNorm" }` |
| **`scale_x`** | Escalona `0.0..1.0` para unidade de engenharia | `{ "type": "scale_x", "srcType": "Real", "destType": "Real", "min": "0.0", "value": "#tmp_rNorm", "max": "100.0", "out": "MD_NivelLitros" }` |
| **`call`** | Chamada de `FC` ou `FB` (com `instance` para FB) | Veja exemplo completo em `examples/partida-direta-selo-lad.json` (ou abaixo). |

### Exemplo de Chamada de `FB` (`call`) dentro do `OB1` (`Main`):
> **Importante:** Antes de importar o `OB1` que chama um `FB` com banco de dados de instância global (ex: `"DB_MotorM1"`), crie e importe primeiro o **`FB`** e o **`InstanceDB`** (`"DB_MotorM1"`), para que o símbolo já exista na compilação!
```json
{
  "type": "call",
  "blockName": "FB_PartidaDiretaSelo",
  "blockType": "FB",
  "instance": "DB_MotorM1",
  "params": [
    { "name": "i_bEmergenciaOk", "section": "Input", "dataType": "Bool", "tag": "I_EmergenciaOk" },
    { "name": "i_bReleTermicoOk", "section": "Input", "dataType": "Bool", "tag": "I_ReleTermicoM1" },
    { "name": "i_bBotaoDesliga", "section": "Input", "dataType": "Bool", "tag": "I_DesligaM1" },
    { "name": "i_bBotaoLiga", "section": "Input", "dataType": "Bool", "tag": "I_LigaM1" },
    { "name": "i_tTempoRegime", "section": "Input", "dataType": "Time", "tag": "T#3s" },
    { "name": "q_bContatorK1", "section": "Output", "dataType": "Bool", "tag": "Q_ContatorM1" },
    { "name": "q_bMotorEmRegime", "section": "Output", "dataType": "Bool", "tag": "Q_M1EmRegime" },
    { "name": "q_bLampadaFalha", "section": "Output", "dataType": "Bool", "tag": "Q_FalhaM1" }
  ]
}
```

---

## 4. Editando ou Criando SimaticML V19 XML Bruto (`FlgNet/v5`)

Se precisar editar um bloco Ladder existente do projeto (via `TiaOpennessCli.exe export-xml`) ou usar instruções não listadas acima (ex: `SR`, `RS`, `CTUD`, `LIMIT`, `IN_RANGE`, `CALCULATE`):

1. **Namespaces obrigatórios no TIA Portal V19:**
   - Raiz: `<Document><Engineering version="V19" />...</Document>`
   - Interface: `<Sections xmlns="http://www.siemens.com/automation/Openness/SW/Interface/v5">`
   - Rede Ladder: `<FlgNet xmlns="http://www.siemens.com/automation/Openness/SW/NetworkSource/FlgNet/v5">`
2. **Regra dos `<Wires>` Equipotenciais e Fechamento de Ramos Paralelos (`<Part Name="O">`):**
   - Em `FlgNet/v5`, **um único `<Wire UId="...">` tem no máximo 1 pino de origem** (`<Powerrail />` ou 1 pino `out`/`eno`/`Q`) e `1..N` pinos de entrada (`in`, `in1`, `en`, `IN`).
   - Se a saída `out` de um contato `UId="22"` abre para dois ramos em paralelo (`UId="23"` e `UId="24"` — *fan-out*), coloque todos dentro do **mesmo** `<Wire>`:
     ```xml
     <Wire UId="30">
       <NameCon UId="22" Name="out" />
       <NameCon UId="23" Name="in" />
       <NameCon UId="24" Name="in" />
     </Wire>
     ```
   - Para **fechar/unir** as saídas de `N` ramos em paralelo (ex: contato de selo — *fan-in*), o SimaticML V19 exige um nó lógico **`<Part Name="O">`** com cardinalidade `N`:
     ```xml
     <Part Name="O" UId="31">
       <TemplateValue Name="Card" Type="Cardinality">2</TemplateValue>
     </Part>
     ```
     Conectando a saída do Ramo 1 em `in1`, a saída do Ramo 2 em `in2` e usando `<NameCon UId="31" Name="out" />` para alimentar o restante do degrau! *(O `Convert-JsonToLadXml.ps1` já gera `<Part Name="O">` automaticamente em todo bloco `"type": "parallel"`).*
   - Pinos de saída de caixas não conectados (como `ET` ou `Q` de um `TON` usado apenas pela tag `.Q`) devem ser fechados com `<OpenCon UId="..." />`.
3. **Validação:** Os schemas XSD oficiais do V19 ficam em `C:\Program Files\Siemens\Automation\Portal V19\PublicAPI\V19\Schemas\SW.PlcBlocks.LADFBD_v5.xsd`.
