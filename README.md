# TIA Portal V19 Engineering (Ladder & Openness) — Plugin para Antigravity

Plugin oficial para **Google Antigravity** (e agentes compatíveis) que integra a IA diretamente ao **Siemens TIA Portal V19** via **TIA Portal Openness**, permitindo criar e inspecionar hardware, redes PROFINET / CAx (`.aml`), tabelas de Tags e programas completos em **Ladder (`LAD`)**, **`DB`**, **`UDT`** e **`SCL`** com **100% dos blocos, Networks e variáveis comentados de forma didática**.

---

## Pré-requisitos no Windows

1. **Windows 10 ou 11 (64 bits)** com **Siemens TIA Portal V19** (STEP 7 Basic ou Professional).
2. Componente oficial gratuito **TIA Portal Openness V19** instalado (*DVD 1 do TIA Portal V19 → `Start.exe` → `Modify` → marcar `TIA Portal Openness`*).
   - *Não é necessário instalar Visual Studio, Python nem .NET SDK — o plugin usa o compilador nativo `.NET Framework 4.8` que já vem no Windows!*

---

## Como Instalar

### Passo 1 — Instalar o Plugin no Antigravity

Pela CLI do Antigravity (`agy`), rode:

```bash
agy plugin install https://github.com/bsarante-crypto/tia-portal-ia
```

*(Ou baixe o repositório / `.zip` e copie a pasta para `%USERPROFILE%\.gemini\config\plugins\tia-portal-v19`).*

### Passo 2 — Liberar a Permissão do Windows para o TIA Openness (1 Única Vez)

O TIA Portal exige que o seu usuário do Windows pertença ao grupo local **`Siemens TIA Openness`** e que o conector esteja no **Whitelist** do Registro para não exibir popups a cada comando.

Execute no PowerShell (ele abrirá automaticamente a janela pedindo permissão de Administrador e fará toda a configuração para o seu usuário do Windows):

```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\tia-portal-v19\skills\tia-portal-v19\scripts\Configurar-TiaOpenness-V19.ps1"
```

*(Se instalou via `agy plugin install` com o nome do repositório, o caminho pode ser `...\plugins\tia-portal-ia\skills\...` — você também pode clicar com o botão direito diretamente no arquivo `Configurar-TiaOpenness-V19.ps1` e escolher **"Executar com o PowerShell"**).*

Ao finalizar, **reinicie o Windows (ou faça Logoff/Login) uma única vez** para ativar a permissão do grupo `Siemens TIA Openness`.

---

## O que esta Skill / Plugin Faz?

| Recurso | Descrição |
| :--- | :--- |
| **Conexão ao Vivo (`Attach`)** | Conecta diretamente na janela aberta do seu TIA Portal V19 em tempo real (ou abre projetos `.ap19` fechados em segundo plano). |
| **Foco em Ladder (`LAD`)** | Compilador declarativo JSON → SimaticML V19 (`Convert-JsonToLadXml.ps1`) validado nos schemas XSD oficiais da Siemens (`FlgNet/v5` + `Interface/v5`): contatos NA/NF/borda P/N, **ramos paralelos (contato de selo)**, bobinas, `Set`/`Reset`, `TON`/`TOF`/`TP`, `CTU`, comparadores, `MOVE`, matemática, `NORM_X`/`SCALE_X` e chamadas de `FC`/`FB`. |
| **100% Comentado (Regra Didática)** | Bloqueia código sem comentário: exige títulos e explicações em linguagem elétrica em todos os Blocos, todas as Networks Ladder, todas as Variáveis de Interface e todas as Tags de I/O (sincronizando automaticamente `pt-BR` e `en-US`). |
| **Hardware, PROFINET e CAx** | Adiciona CPUs S7-1200/S7-1500, espeta cartões DI/DQ/AI/AQ nos slots, configura IPs/redes PROFINET e exporta/importa topologias completas em AutomationML (`.aml`). |
| **Autocorreção na Compilação** | Compila Hardware e Software (`ICompilable`) lendo todos os erros e avisos do TIA Portal V19 para entregar o projeto com `0` erros. |

---

## Exemplos de Prompts para Usar no Antigravity

Com uma pasta de projeto `.ap19` aberta no Antigravity (e o projeto aberto na tela do TIA Portal V19):

- *"Inspecione o projeto TIA Portal V19 aberto e liste a CPU, os cartões, endereços de I/O e blocos existentes."*
- *"Adicione um cartão de 16 entradas digitais SM 1221 no slot 2 e um cartão de 16 saídas digitais SM 1222 no slot 3 do PLC_1."*
- *"Crie uma tabela de tags comentada e um bloco FB em Ladder (LAD) para partida direta com selo, botão de emergência NF, relé térmico NF, botão desliga NF, botão liga NA e sinaleiro de falha."*
- *"Crie um programa em Ladder (em bloco FB) para um semáforo de 2 tempos com tempos configurados via DB e modo de falha externa piscando amarelo nos dois semáforos até o reset."*
