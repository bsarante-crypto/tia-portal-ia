# Catálogo Prático de Hardware (MLFB / OrderNumbers) e Slots — TIA Portal V19

No TIA Portal Openness V19 (`add-cpu`, `add-module`, `add-io-device`), todo componente de hardware é identificado pela string:
```text
OrderNumber:<Codigo_MLFB>/<Versao_Firmware>
```
*(Atenção aos espaços exatos do MLFB da Siemens: ex. `6ES7 215-1AG40-0XB0/V4.6` — um espaço após `6ES7`)*.

---

## 1. Regras de Slots na Família SIMATIC S7-1200

| Posição / Slot | O que vai neste Slot | Observação |
| :--- | :--- | :--- |
| **Slot `1`** | **CPU S7-1200** | Criada automaticamente ao rodar `add-cpu`. |
| **Slots `2` a `9`** *(direita da CPU)* | **Módulos de Sinais (`SM 1221`, `SM 1222`, `SM 1223`, `SM 1231`, `SM 1232`, `SM 1234`)** | `1211C` não aceita SM; `1212C` aceita até 2 SMs (slots 2..3); `1214C`/`1215C`/`1217C` aceitam até 8 SMs (slots 2..9). |
| **Slot `1` (subslot da CPU)** | **Signal Board (`SB 1221`, `SB 1222`, `SB 1223`, `SB 1231`, `SB 1232`)** | Placa frontal encaixada sobre a CPU (geralmente posição `65` ou testada via `CanPlugNew`). |
| **Slots `101` a `103`** *(esquerda da CPU)* | **Módulos de Comunicação (`CM 1241` RS232/RS485, `CM 1243-5`, `CP 1243-1`)** | Até 3 módulos de comunicação à esquerda da CPU (`101`, `102`, `103`). |

---

## 2. CPUs SIMATIC S7-1200 Geração V4 (Firmware `V4.6` no TIA V19)

| Modelo da CPU | Alimentação / Entradas / Saídas | I/O Integrado | `OrderNumber` para `add-cpu` |
| :--- | :--- | :--- | :--- |
| **CPU 1211C DC/DC/DC** | 24VDC / 24VDC / Transistor | 6 DI / 4 DQ / 2 AI | `OrderNumber:6ES7 211-1AE40-0XB0/V4.6` |
| **CPU 1211C AC/DC/Rly** | 120-240VAC / 24VDC / Relé | 6 DI / 4 DQ / 2 AI | `OrderNumber:6ES7 211-1BE40-0XB0/V4.6` |
| **CPU 1212C DC/DC/DC** | 24VDC / 24VDC / Transistor | 8 DI / 6 DQ / 2 AI | `OrderNumber:6ES7 212-1AE40-0XB0/V4.6` |
| **CPU 1212C AC/DC/Rly** | 120-240VAC / 24VDC / Relé | 8 DI / 6 DQ / 2 AI | `OrderNumber:6ES7 212-1BE40-0XB0/V4.6` |
| **CPU 1214C DC/DC/DC** | 24VDC / 24VDC / Transistor | 14 DI / 10 DQ / 2 AI | `OrderNumber:6ES7 214-1AG40-0XB0/V4.6` |
| **CPU 1214C AC/DC/Rly** | 120-240VAC / 24VDC / Relé | 14 DI / 10 DQ / 2 AI | `OrderNumber:6ES7 214-1BG40-0XB0/V4.6` |
| **CPU 1214C DC/DC/Rly** | 24VDC / 24VDC / Relé | 14 DI / 10 DQ / 2 AI | `OrderNumber:6ES7 214-1HG40-0XB0/V4.6` |
| **CPU 1215C DC/DC/DC** | 24VDC / 24VDC / Transistor (2 portas PN) | 14 DI / 10 DQ / 2 AI / 2 AQ | `OrderNumber:6ES7 215-1AG40-0XB0/V4.6` |
| **CPU 1215C AC/DC/Rly** | 120-240VAC / 24VDC / Relé (2 portas PN) | 14 DI / 10 DQ / 2 AI / 2 AQ | `OrderNumber:6ES7 215-1BG40-0XB0/V4.6` |
| **CPU 1215C DC/DC/Rly** | 24VDC / 24VDC / Relé (2 portas PN) | 14 DI / 10 DQ / 2 AI / 2 AQ | `OrderNumber:6ES7 215-1HG40-0XB0/V4.6` |
| **CPU 1217C DC/DC/DC** | 24VDC / Line Driver / Transistor | 14 DI / 10 DQ / 2 AI / 2 AQ | `OrderNumber:6ES7 217-1AG40-0XB0/V4.6` |

> **Endereços Padrão do I/O Integrado na CPU S7-1200:**
> - Entradas Digitais integradas: `%I0.0` .. `%I0.7` e `%I1.0` .. `%I1.5` (nas 1214C/1215C).
> - Saídas Digitais integradas: `%Q0.0` .. `%Q0.7` e `%Q1.0` .. `%Q1.1` (nas 1214C/1215C).
> - Entradas Analógicas integradas (`0..10V`): `%IW64` e `%IW66`.
> - Saídas Analógicas integradas (na 1215C/1217C): `%QW64` e `%QW66`.

---

## 3. Cartões de Expansão S7-1200 (`SM 12xx` — Slots `2..9`)

| Módulo | Descrição | `OrderNumber` para `add-module` |
| :--- | :--- | :--- |
| **SM 1221 DI 8x24VDC** | 8 Entradas Digitais 24VDC | `OrderNumber:6ES7 221-1BF32-0XB0/V2.1` |
| **SM 1221 DI 16x24VDC** | 16 Entradas Digitais 24VDC | `OrderNumber:6ES7 221-1BH32-0XB0/V2.1` |
| **SM 1222 DQ 8x24VDC** | 8 Saídas Digitais Transistor 0.5A | `OrderNumber:6ES7 222-1BF32-0XB0/V2.1` |
| **SM 1222 DQ 16x24VDC** | 16 Saídas Digitais Transistor 0.5A | `OrderNumber:6ES7 222-1BH32-0XB0/V2.1` |
| **SM 1222 DQ 8xRelay** | 8 Saídas a Relé 2A | `OrderNumber:6ES7 222-1HF32-0XB0/V2.1` |
| **SM 1222 DQ 16xRelay** | 16 Saídas a Relé 2A | `OrderNumber:6ES7 222-1HH32-0XB0/V2.1` |
| **SM 1223 DI8/DQ8 24VDC** | Misto 8 DI + 8 DQ Transistor | `OrderNumber:6ES7 223-1BH32-0XB0/V2.1` |
| **SM 1223 DI16/DQ16 24VDC** | Misto 16 DI + 16 DQ Transistor | `OrderNumber:6ES7 223-1BL32-0XB0/V2.1` |
| **SM 1223 DI8/DQ8 Relay** | Misto 8 DI + 8 DQ Relé | `OrderNumber:6ES7 223-1PH32-0XB0/V2.1` |
| **SM 1231 AI 4x13bit** | 4 Entradas Analógicas (`±10V` / `0..20mA`) | `OrderNumber:6ES7 231-4HD32-0XB0/V2.1` |
| **SM 1231 AI 8x13bit** | 8 Entradas Analógicas (`±10V` / `0..20mA`) | `OrderNumber:6ES7 231-4HF32-0XB0/V2.1` |
| **SM 1231 AI 4xRTD** | 4 Entradas Pt100 / RTD 16 bits | `OrderNumber:6ES7 231-5PD32-0XB0/V2.1` |
| **SM 1232 AQ 2x14bit** | 2 Saídas Analógicas (`±10V` / `0..20mA`) | `OrderNumber:6ES7 232-4HB32-0XB0/V2.1` |
| **SM 1232 AQ 4x14bit** | 4 Saídas Analógicas (`±10V` / `0..20mA`) | `OrderNumber:6ES7 232-4HD32-0XB0/V2.1` |
| **SM 1234 AI4/AQ2** | Misto 4 AI (13bit) + 2 AQ (14bit) | `OrderNumber:6ES7 234-4HE32-0XB0/V2.1` |
| **CM 1241 RS422/485** *(Slot 101)* | Módulo Serial Modbus RTU RS485 | `OrderNumber:6ES7 241-1CH32-0XB0/V2.2` |

*(Dica: Se uma revisão específica de firmware — ex. `/V2.1` vs `/V2.2` ou `/V2.0` — variar no catálogo instalado, teste a versão adjacente ou exporte um `.aml` via `cax-export` para ver o `TypeIdentifier` exato disponível na instalação).*

---

## 4. CPUs SIMATIC S7-1500 Comuns (Firmware `V3.1` no TIA V19)

- **CPU 1511-1 PN:** `OrderNumber:6ES7 511-1AL03-0AB0/V3.1` (Slots `2..31` para cartões `MP`/`DI`/`DQ`/`AI`/`AQ`).
- **CPU 1513-1 PN:** `OrderNumber:6ES7 513-1AM03-0AB0/V3.1`
- **CPU 1515-2 PN:** `OrderNumber:6ES7 515-2AN03-0AB0/V3.1`
- **CPU 1512SP-1 PN (ET 200SP CPU):** `OrderNumber:6ES7 512-1DM03-0AB0/V3.1`

---

## 5. Uso de CAx / AutomationML (`.aml`)

Para exportar toda a topologia atual de hardware do projeto para estudo, backup ou replicação de múltiplos racks/remotas em XML:
```powershell
TiaOpennessCli.exe cax-export --project "C:\caminho\Projeto.ap19" --out ".\hardware.aml"
TiaOpennessCli.exe cax-import --project "C:\caminho\Projeto.ap19" --in ".\hardware.aml" --mode RetainTiaDevice --save
```
