---
name: tia-portal-v19
description: >-
  Automates Siemens TIA Portal V19 PLC engineering via TIA Portal Openness: inspects or creates .ap19 projects,
  adds S7-1200/S7-1500/ET 200SP hardware, expansion modules, PROFINET subnets, and CAx (.aml) configurations,
  manages PLC Tag Tables, and programs 100% commented Ladder (LAD), SCL, Global DB, and UDT blocks with automatic
  hardware/software compilation and error recovery. Activate whenever the user works with TIA Portal V19, .ap19 projects,
  Siemens PLCs/CLPs, Ladder (LAD), SCL, PROFINET, or industrial automation programming.
---

# TIA Portal V19 Engineering Skill (LAD, Hardware & Openness)

Use this skill to engineer, inspect, modify, and compile **Siemens TIA Portal V19 (`.ap19`)** projects directly on Windows—whether the project is currently open in the user's TIA Portal V19 UI (`Attach()`) or closed on disk (`Headless`).

> **Resolve `<SKILL_DIR>` first:** `<SKILL_DIR>` is the directory containing this `SKILL.md` file. All helper scripts and references below are relative to `<SKILL_DIR>`.

---

## Mandatory Engineering & Didactic Rules

1. **Never edit binary `System\PEData.plf` or `System\PEData.idx` directly:** TIA Portal uses an append-only object graph protected by a 32-byte cryptographic footer; direct edits corrupt the `.ap19` project. Always act through `TiaOpennessCli.exe` (or CAx `.aml` import/export).
2. **Default to Ladder (`LAD`) for control logic:** Most industrial electricians and students read **Ladder (`LAD`)** best. Unless the user explicitly asks for `SCL`, implement `OB`, `FB`, and `FC` control logic in **Ladder (`LAD`)** using [Convert-JsonToLadXml.ps1](./scripts/Convert-JsonToLadXml.ps1). Use External Sources (`.udt`, `.db`) for structured UDTs and Global Data Blocks, and `.scl` only when requested or for heavy math/array routines.
3. **100% Mandatory Didactic Comments (Zero Exceptions):**
   - **Every Block (`OB`, `FB`, `FC`, `DB`, `UDT`)** MUST have a clear `Title` and detailed `Comment`.
   - **Every Ladder Network** MUST have both a `Title` and a didactic `Comment` explaining how the electrical rung works (contacts, seal-in/selo branches, interlocks, timers, coils).
   - **Every Variable (`Input`, `Output`, `InOut`, `Static`, `Temp`, `Constant`), DB/UDT field, and PLC Tag** MUST have a descriptive `Comment`—explicitly noting physical contact logic (`1 = Normal / Contato NF fechado, 0 = Emergência/Sobrecarga`) for safety/stop inputs!
   - Read [commenting-standards.md](./references/commenting-standards.md) before generating tags or blocks. Both `Convert-JsonToLadXml.ps1` and `TiaOpennessCli.exe` enforce this rule and reject uncommented items.
4. **Always Compile & Self-Heal:** Never finish after importing XML or sources without running `TiaOpennessCli.exe compile --save`. If `totalErrors > 0`, read the JSON `messages` (`path` + `description`), fix the offending tag/type/network, re-import, and re-compile until `totalErrors == 0`.

---

## Step 0: Preflight & Building `TiaOpennessCli.exe`

Before running your first Openness command on a machine, check if `<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe` exists:

1. If `TiaOpennessCli.exe` does **not** exist yet, compile it with Windows' built-in `.NET Framework 4.8` compiler:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "<SKILL_DIR>\scripts\build-cli.ps1" -RegisterWhitelist
   ```
2. Run a quick status check:
   ```powershell
   & "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" status
   ```
   - Verify `"engineeringDllFound": true`. (If `false`, TIA Portal Openness V19 is not installed yet in `C:\Program Files\Siemens\Automation\Portal V19\PublicAPI\V19\Siemens.Engineering.dll`).
   - Verify `"userInSiemensTiaOpennessGroup": true`. (If `false`, tell the user to run `<SKILL_DIR>\scripts\Configurar-TiaOpenness-V19.ps1` — right-click → *Run with PowerShell*, which auto-elevates as Administrator, adds their Windows user to `Siemens TIA Openness`, compiles `TiaOpennessCli.exe`, and registers the Registry Whitelist — and then restart/log off Windows once).
   - Note `"runningTiaProcesses"`: if TIA Portal V19 is open with the target `.ap19`, `TiaOpennessCli.exe` automatically attaches live to the open UI window! On the very first connection, if TIA Portal displays an *Openness Access* security dialog, ask the user to click **"Yes to all"**.

---

## Standard Engineering Workflow

### 1. Inspect Existing Project (or Create New Project)
Always inspect the `.ap19` project and its existing tags before adding hardware or code so you respect existing PLC names, slot numbers, `%I`/`%Q` addresses, and tag names:
```powershell
# Inspect devices, slots, I/O addresses, subnets, blocks, UDTs, and active languages:
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" inspect --project "C:\path\Project.ap19"

# List existing PLC tags and constants:
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" list-tags --project "C:\path\Project.ap19" --device "PLC_1"
```
To create a brand-new V19 project:
```powershell
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" create-project --dir "C:\path\Folder" --name "MeuProjeto"
```

### 2. Configure Hardware, Expansion Modules & PROFINET / CAx
Consult [hardware-catalog-mlfb.md](./references/hardware-catalog-mlfb.md) for exact `OrderNumber:<MLFB>/<Firmware>` strings and slot rules (S7-1200 Signal Modules go in slots `2..9`, comm modules in `101..103`).
```powershell
# Add CPU with PROFINET IP and Subnet:
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" add-cpu --project "C:\path\Project.ap19" `
  --mlfb "OrderNumber:6ES7 215-1AG40-0XB0/V4.6" --name "PLC_1" --ip "192.168.0.1" --mask "255.255.255.0" --subnet "PN_IE_1" --save

# Plug expansion module into Slot 2 (optionally setting Input/Output start byte addresses):
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" add-module --project "C:\path\Project.ap19" `
  --device "PLC_1" --mlfb "OrderNumber:6ES7 221-1BH32-0XB0/V2.1" --name "DI16_Slot2" --slot 2 --in-addr 8 --save

# Or export/import complete hardware topologies via AutomationML (.aml):
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" cax-export --project "C:\path\Project.ap19" --out ".\hw.aml"
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" cax-import --project "C:\path\Project.ap19" --in ".\hw.aml" --mode RetainTiaDevice --save
```

### 3. Create / Update Commented PLC Tags & User Constants
Write a UTF-8 JSON file (every tag and constant **must** have `"comment"`) following [commenting-standards.md](./references/commenting-standards.md) and run:
```powershell
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" sync-tags --project "C:\path\Project.ap19" --device "PLC_1" --json ".\tags.json" --save
```

### 4. Import PLC Data Types (`.udt`) and Global Data Blocks (`.db`)
Import dependencies **before** the blocks that reference them (`UDT` → `Global DB` → `FC`/`FB` → `InstanceDB` → `OB1`). Follow the exact syntax in [scl-db-udt-templates.md](./references/scl-db-udt-templates.md):
```powershell
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" import-source --project "C:\path\Project.ap19" --device "PLC_1" --file ".\udtDadosMotor.udt" --save
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" import-source --project "C:\path\Project.ap19" --device "PLC_1" --file ".\DB_Motores.db" --save
```

### 5. Program Commented Ladder (`LAD`) Blocks (`FB`, `FC`, `InstanceDB`, `OB1`)
Read [simaticml-lad-v19.md](./references/simaticml-lad-v19.md) and see the working reference [partida-direta-selo-lad.json](./examples/partida-direta-selo-lad.json).
1. Author a declarative UTF-8 JSON file for each `FB`, `FC`, `InstanceDB`, and `OB` (`Main`), ensuring every block, variable, and network has rich Portuguese comments.
2. Convert JSON to XSD-compliant SimaticML V19 XML:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "<SKILL_DIR>\scripts\Convert-JsonToLadXml.ps1" `
     -JsonPath ".\FB_PartidaDiretaSelo.json" -OutXmlPath ".\FB_PartidaDiretaSelo.xml"
   ```
3. Import into TIA Portal V19 (`TiaOpennessCli.exe` automatically adapts `<MultiLanguageText>` and `<MultilingualTextItem>` across all active languages of the project, such as `pt-BR` and `en-US`):
   ```powershell
   & "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" import-xml --project "C:\path\Project.ap19" --device "PLC_1" --file ".\FB_PartidaDiretaSelo.xml" --save
   ```
4. **Inspecting or refactoring existing Ladder blocks:** Export first with `export-xml`:
   ```powershell
   & "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" export-xml --project "C:\path\Project.ap19" --device "PLC_1" --block "Main" --out ".\Main_export.xml"
   ```

### 6. Compile Hardware & Software and Save
Always run full compilation at the end and inspect the JSON output:
```powershell
& "<SKILL_DIR>\scripts\bin\TiaOpennessCli.exe" compile --project "C:\path\Project.ap19" --device "PLC_1" --save
```
Confirm `"ok": true` and `"totalErrors": 0` before reporting completion to the user!

---

## Progressive Reference Index
- [commenting-standards.md](./references/commenting-standards.md): Mandatory didactic commenting standards for Tags, Variables, Blocks, and Ladder Networks.
- [simaticml-lad-v19.md](./references/simaticml-lad-v19.md): Complete JSON Ladder specification (`NO`, `NC`, `P`/`N`, `parallel` seal-in branches, `coil`/`set`/`reset`, `ton`/`tof`/`tp`, `ctu`, `compare`, `move`, math, `norm_x`/`scale_x`, `call`) and raw `FlgNet/v5` XML rules.
- [scl-db-udt-templates.md](./references/scl-db-udt-templates.md): Commented templates for `.udt`, `.db`, and `.scl` external sources.
- [hardware-catalog-mlfb.md](./references/hardware-catalog-mlfb.md): S7-1200 & S7-1500 OrderNumbers (MLFB + firmware), slot numbering rules, integrated I/O addresses, and CAx `.aml` usage.
