<#
.SYNOPSIS
  Converte uma especificacao JSON declarativa e 100% comentada em um arquivo XML SimaticML V19 valido para blocos Ladder (LAD) OB, FB, FC ou InstanceDB.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$JsonPath,

    [Parameter(Mandatory = $true)]
    [string]$OutXmlPath,

    [string]$Language = "pt-BR"
)

$ErrorActionPreference = "Stop"

function Escape-Xml([string]$s) {
    if ($null -eq $s) { return "" }
    return [System.Security.SecurityElement]::Escape($s)
}

$rawJson = Get-Content -Path $JsonPath -Raw -Encoding UTF8
$spec = $rawJson | ConvertFrom-Json

$blockType = [string]$spec.blockType # OB | FB | FC | InstanceDB
$blockName = [string]$spec.name
$blockNumber = if ($null -ne $spec.number) { [int]$spec.number } else { 1 }
$autoNumber = if ($null -ne $spec.autoNumber) { [bool]$spec.autoNumber } else { ($blockType -ne "OB") }
$blockTitle = [string]$spec.title
$blockComment = [string]$spec.comment

if ([string]::IsNullOrWhiteSpace($blockName)) { throw "Campo obrigatorio 'name' ausente no JSON." }
if ($blockType -notin @("OB", "FB", "FC", "InstanceDB")) {
    throw "blockType invalido: '$blockType'. Use OB, FB, FC ou InstanceDB."
}

if ($blockType -ne "InstanceDB") {
    if ([string]::IsNullOrWhiteSpace($blockTitle) -or [string]::IsNullOrWhiteSpace($blockComment)) {
        throw "REGRA DIDATICA: O bloco '$blockName' DEVE possuir 'title' e 'comment' preenchidos explicando sua funcao!"
    }
}

$script:globalId = 0
function Next-HexId {
    $script:globalId++
    return $script:globalId.ToString("X")
}

# --- InstanceDB Fast Path ---
if ($blockType -eq "InstanceDB") {
    $instanceOfName = [string]$spec.instanceOfName
    if ([string]::IsNullOrWhiteSpace($instanceOfName)) {
        throw "InstanceDB exige 'instanceOfName' com o nome do FB correspondente."
    }
    $id0 = "0"
    $xmlText = @"
<?xml version="1.0" encoding="utf-8"?>
<Document>
  <Engineering version="V19" />
  <SW.Blocks.InstanceDB ID="$id0">
    <AttributeList>
      <AutoNumber>$($autoNumber.ToString().ToLowerInvariant())</AutoNumber>
      <InstanceOfName>$(Escape-Xml $instanceOfName)</InstanceOfName>
      <InstanceOfType>FB</InstanceOfType>
      <Interface><Sections xmlns="http://www.siemens.com/automation/Openness/SW/Interface/v5"><Section Name="Input" /><Section Name="Output" /><Section Name="InOut" /><Section Name="Static" /></Sections></Interface>
      <Name>$(Escape-Xml $blockName)</Name>
      <Namespace />
      <Number>$blockNumber</Number>
      <ProgrammingLanguage>DB</ProgrammingLanguage>
    </AttributeList>
    <ObjectList>
      <MultilingualText ID="$(Next-HexId)" CompositionName="Comment">
        <ObjectList>
          <MultilingualTextItem ID="$(Next-HexId)" CompositionName="Items">
            <AttributeList>
              <Culture>$Language</Culture>
              <Text>$(Escape-Xml $blockComment)</Text>
            </AttributeList>
          </MultilingualTextItem>
        </ObjectList>
      </MultilingualText>
      <MultilingualText ID="$(Next-HexId)" CompositionName="Title">
        <ObjectList>
          <MultilingualTextItem ID="$(Next-HexId)" CompositionName="Items">
            <AttributeList>
              <Culture>$Language</Culture>
              <Text>$(Escape-Xml $blockTitle)</Text>
            </AttributeList>
          </MultilingualTextItem>
        </ObjectList>
      </MultilingualText>
    </ObjectList>
  </SW.Blocks.InstanceDB>
</Document>
"@
    $parentDir = Split-Path -Parent ([System.IO.Path]::GetFullPath($OutXmlPath))
    if (-not (Test-Path $parentDir)) { New-Item -ItemType Directory -Force -Path $parentDir | Out-Null }
    [System.IO.File]::WriteAllText($OutXmlPath, $xmlText, (New-Object System.Text.UTF8Encoding($true)))
    Write-Output "XML InstanceDB V19 gerado com sucesso: $OutXmlPath"
    exit 0
}

# --- Build Interface Sections (v5) ---
function Render-InterfaceMember($m) {
    $mName = [string]$m.name
    $mType = [string]$m.dataType
    $mComment = [string]$m.comment
    if ([string]::IsNullOrWhiteSpace($mName) -or [string]::IsNullOrWhiteSpace($mType)) {
        throw "Variavel na interface do bloco '$blockName' sem 'name' ou 'dataType'."
    }
    if ([string]::IsNullOrWhiteSpace($mComment)) {
        throw "REGRA DIDATICA: A variavel '$mName' ($mType) no bloco '$blockName' DEVE ter um 'comment' explicativo!"
    }

    $verAttr = ""
    if ($mType -in @("TON_TIME", "TOF_TIME", "TP_TIME", "IEC_TIMER", "CTU_INT", "CTD_INT", "CTUD_INT")) {
        $verAttr = ' Version="1.0"'
    }
    $retAttr = ""
    if ($null -ne $m.retain -and [bool]$m.retain) {
        $retAttr = ' Remanence="Retain"'
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("          <Member Name=`"$(Escape-Xml $mName)`" Datatype=`"$(Escape-Xml $mType)`"$verAttr$retAttr>")
    [void]$sb.AppendLine("            <Comment>")
    [void]$sb.AppendLine("              <MultiLanguageText Lang=`"$Language`">$(Escape-Xml $mComment)</MultiLanguageText>")
    [void]$sb.AppendLine("            </Comment>")
    if ($null -ne $m.startValue -and ([string]$m.startValue).Length -gt 0) {
        [void]$sb.AppendLine("            <StartValue>$(Escape-Xml ([string]$m.startValue))</StartValue>")
    }
    [void]$sb.AppendLine("          </Member>")
    return $sb.ToString().TrimEnd()
}

function Render-Section([string]$secName, $members) {
    if ($null -eq $members -or @($members).Count -eq 0) {
        return "        <Section Name=`"$secName`" />"
    }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("        <Section Name=`"$secName`">")
    foreach ($m in @($members)) {
        [void]$sb.AppendLine((Render-InterfaceMember $m))
    }
    [void]$sb.Append("        </Section>")
    return $sb.ToString()
}

$iface = $spec.interface
$ifaceLines = New-Object System.Collections.Generic.List[string]
if ($blockType -eq "OB") {
    $ifaceLines.Add((Render-Section "Input" ($iface.input)))
    $ifaceLines.Add((Render-Section "Temp" ($iface.temp)))
    $ifaceLines.Add((Render-Section "Constant" ($iface.constant)))
} elseif ($blockType -eq "FB") {
    $ifaceLines.Add((Render-Section "Input" ($iface.input)))
    $ifaceLines.Add((Render-Section "Output" ($iface.output)))
    $ifaceLines.Add((Render-Section "InOut" ($iface.inOut)))
    $ifaceLines.Add((Render-Section "Static" ($iface.static)))
    $ifaceLines.Add((Render-Section "Temp" ($iface.temp)))
    $ifaceLines.Add((Render-Section "Constant" ($iface.constant)))
} elseif ($blockType -eq "FC") {
    $ifaceLines.Add((Render-Section "Input" ($iface.input)))
    $ifaceLines.Add((Render-Section "Output" ($iface.output)))
    $ifaceLines.Add((Render-Section "InOut" ($iface.inOut)))
    $ifaceLines.Add((Render-Section "Temp" ($iface.temp)))
    $ifaceLines.Add((Render-Section "Constant" ($iface.constant)))
    $retType = if ($null -ne $spec.returnType -and ([string]$spec.returnType).Length -gt 0) { [string]$spec.returnType } else { "Void" }
    $ifaceLines.Add("        <Section Name=`"Return`"><Member Name=`"Ret_Val`" Datatype=`"$(Escape-Xml $retType)`" /></Section>")
}
$interfaceXml = ($ifaceLines -join "`r`n")

# --- Build FlgNet v5 Networks ---
function Build-FlgNetXml($net, [int]$netIndex) {
    $script:uid = 20
    function Next-UId { $script:uid++; return $script:uid }

    $partsXml = New-Object System.Collections.Generic.List[string]
    $wiresXml = New-Object System.Collections.Generic.List[string]

    function Add-OperandAccess([string]$expr, [string]$defaultLiteralType = "Int") {
        $u = Next-UId
        $trimmed = $expr.Trim()

        # 1. Local variable (#Var or #Struct.Field)
        if ($trimmed.StartsWith("#")) {
            $clean = $trimmed.Substring(1)
            $segs = $clean -split "\."
            $comps = ($segs | ForEach-Object { "<Component Name=`"$(Escape-Xml ($_.Trim('"')))`" />" }) -join ""
            $partsXml.Add("      <Access Scope=`"LocalVariable`" UId=`"$u`"><Symbol>$comps</Symbol></Access>")
            return $u
        }

        # 2. Typed constant (T#5s, TIME#10s, INT#10, 16#FF, TRUE, FALSE)
        if ($trimmed -match "^(T|TIME|S5T|INT|DINT|UINT|WORD|DWORD|BYTE|REAL|LREAL|TOD|DATE|16|2|8)#" -or
            $trimmed -in @("TRUE", "FALSE", "true", "false")) {
            $val = if ($trimmed -in @("true", "false")) { $trimmed.ToUpperInvariant() } else { $trimmed }
            $partsXml.Add("      <Access Scope=`"TypedConstant`" UId=`"$u`"><Constant><ConstantValue>$(Escape-Xml $val)</ConstantValue></Constant></Access>")
            return $u
        }

        # 3. Numeric literal (integer or float)
        if ($trimmed -match "^-?\d+(\.\d+)?$") {
            $cType = if ($trimmed.Contains(".")) { "Real" } else { $defaultLiteralType }
            $partsXml.Add("      <Access Scope=`"LiteralConstant`" UId=`"$u`"><Constant><ConstantType>$cType</ConstantType><ConstantValue>$trimmed</ConstantValue></Constant></Access>")
            return $u
        }

        # 4. Global tag or DB symbol ("Tag" or "dbData".Field)
        $segs = $trimmed -split "\."
        $comps = ($segs | ForEach-Object { "<Component Name=`"$(Escape-Xml ($_.Trim('"')))`" />" }) -join ""
        $partsXml.Add("      <Access Scope=`"GlobalVariable`" UId=`"$u`"><Symbol>$comps</Symbol></Access>")
        return $u
    }

    function Render-InstanceXml([string]$instExpr) {
        $instU = Next-UId
        $trimmed = $instExpr.Trim()
        $scope = if ($trimmed.StartsWith("#")) { "LocalVariable" } else { "GlobalVariable" }
        $clean = if ($trimmed.StartsWith("#")) { $trimmed.Substring(1) } else { $trimmed }
        $segs = $clean -split "\."
        $comps = ($segs | ForEach-Object { "<Component Name=`"$(Escape-Xml ($_.Trim('"')))`" />" }) -join ""
        return "<Instance Scope=`"$scope`" UId=`"$instU`">$comps</Instance>"
    }

    function Emit-Wire([string[]]$endpoints) {
        $wU = Next-UId
        $body = ($endpoints -join "")
        $wiresXml.Add("      <Wire UId=`"$wU`">$body</Wire>")
    }

    # Compiles a condition node (contact, compare, series, parallel)
    # Input: array of upstream source endpoint XML strings (e.g. @("<Powerrail />") or @("<NameCon UId=`"22`" Name=`"out`" />"))
    # Output: array of downstream output endpoint XML strings
    function Compile-Condition($cond, [string[]]$upstreamSources) {
        $kind = ([string]$cond.type).ToLowerInvariant()

        if ($kind -in @("no", "nc", "contact", "p", "n")) {
            $opU = Add-OperandAccess ([string]$cond.tag)
            $pU = Next-UId

            if ($kind -in @("p", "n")) {
                $partName = if ($kind -eq "p") { "PContact" } else { "NContact" }
                if ([string]::IsNullOrWhiteSpace([string]$cond.edgeTag)) {
                    throw "Network ${netIndex}: Contato de borda ('$kind') em '$($cond.tag)' exige o campo 'edgeTag' (bit de memoria de borda)."
                }
                $bitU = Add-OperandAccess ([string]$cond.edgeTag)
                $partsXml.Add("      <Part Name=`"$partName`" UId=`"$pU`" />")
                Emit-Wire ($upstreamSources + @("<NameCon UId=`"$pU`" Name=`"in`" />"))
                Emit-Wire @("<IdentCon UId=`"$opU`" />", "<NameCon UId=`"$pU`" Name=`"operand`" />")
                Emit-Wire @("<IdentCon UId=`"$bitU`" />", "<NameCon UId=`"$pU`" Name=`"bit`" />")
                return , @("<NameCon UId=`"$pU`" Name=`"out`" />")
            } else {
                $isNc = ($kind -eq "nc") -or ($null -ne $cond.negated -and [bool]$cond.negated)
                if ($isNc) {
                    $partsXml.Add("      <Part Name=`"Contact`" UId=`"$pU`"><Negated Name=`"operand`" /></Part>")
                } else {
                    $partsXml.Add("      <Part Name=`"Contact`" UId=`"$pU`" />")
                }
                Emit-Wire ($upstreamSources + @("<NameCon UId=`"$pU`" Name=`"in`" />"))
                Emit-Wire @("<IdentCon UId=`"$opU`" />", "<NameCon UId=`"$pU`" Name=`"operand`" />")
                return , @("<NameCon UId=`"$pU`" Name=`"out`" />")
            }
        }
        elseif ($kind -eq "compare") {
            # op: Eq, Ne, Gt, Ge, Lt, Le
            $cmpOp = [string]$cond.op
            $dType = if ($null -ne $cond.dataType) { [string]$cond.dataType } else { "Int" }
            $in1U = Add-OperandAccess ([string]$cond.in1) $dType
            $in2U = Add-OperandAccess ([string]$cond.in2) $dType
            $pU = Next-UId
            $partsXml.Add("      <Part Name=`"$cmpOp`" UId=`"$pU`"><TemplateValue Name=`"SrcType`" Type=`"Type`">$dType</TemplateValue></Part>")
            Emit-Wire ($upstreamSources + @("<NameCon UId=`"$pU`" Name=`"pre`" />"))
            Emit-Wire @("<IdentCon UId=`"$in1U`" />", "<NameCon UId=`"$pU`" Name=`"in1`" />")
            Emit-Wire @("<IdentCon UId=`"$in2U`" />", "<NameCon UId=`"$pU`" Name=`"in2`" />")
            return , @("<NameCon UId=`"$pU`" Name=`"out`" />")
        }
        elseif ($kind -eq "series") {
            $curr = $upstreamSources
            foreach ($step in @($cond.items)) {
                $curr = Compile-Condition $step $curr
            }
            return , $curr
        }
        elseif ($kind -eq "parallel") {
            $branchOutputs = New-Object System.Collections.Generic.List[string]
            foreach ($branch in @($cond.branches)) {
                $outs = Compile-Condition $branch $upstreamSources
                foreach ($o in $outs) { $branchOutputs.Add($o) }
            }
            if ($branchOutputs.Count -gt 1) {
                $orU = Next-UId
                $card = $branchOutputs.Count
                $partsXml.Add("      <Part Name=`"O`" UId=`"$orU`"><TemplateValue Name=`"Card`" Type=`"Cardinality`">$card</TemplateValue></Part>")
                for ($bi = 0; $bi -lt $card; $bi++) {
                    $pinIdx = $bi + 1
                    Emit-Wire @($branchOutputs[$bi], "<NameCon UId=`"$orU`" Name=`"in$pinIdx`" />")
                }
                return , @("<NameCon UId=`"$orU`" Name=`"out`" />")
            }
            return , $branchOutputs.ToArray()
        }
        else {
            throw "Network ${netIndex}: Tipo de condicao Ladder desconhecido: '$kind' (use NO, NC, P, N, compare, series ou parallel)."
        }
    }

    # Evaluate rung conditions (if omitted, connects directly to Powerrail!)
    $rungSources = @("<Powerrail />")
    if ($null -ne $net.conditions) {
        foreach ($c in @($net.conditions)) {
            $rungSources = Compile-Condition $c $rungSources
        }
    }

    # Evaluate actions / outputs
    $actions = @($net.outputs)
    if ($actions.Count -eq 0) {
        throw "Network ${netIndex}: Nenhuma saida/acao definida em 'outputs'."
    }

    foreach ($act in $actions) {
        $aType = ([string]$act.type).ToLowerInvariant()

        if ($aType -in @("coil", "negcoil", "set", "reset")) {
            $opU = Add-OperandAccess ([string]$act.tag)
            $pU = Next-UId
            if ($aType -eq "coil") {
                $partsXml.Add("      <Part Name=`"Coil`" UId=`"$pU`" />")
            } elseif ($aType -eq "negcoil") {
                $partsXml.Add("      <Part Name=`"Coil`" UId=`"$pU`"><Negated Name=`"in`" /></Part>")
            } elseif ($aType -eq "set") {
                $partsXml.Add("      <Part Name=`"SCoil`" UId=`"$pU`" />")
            } elseif ($aType -eq "reset") {
                $partsXml.Add("      <Part Name=`"RCoil`" UId=`"$pU`" />")
            }
            Emit-Wire ($rungSources + @("<NameCon UId=`"$pU`" Name=`"in`" />"))
            Emit-Wire @("<IdentCon UId=`"$opU`" />", "<NameCon UId=`"$pU`" Name=`"operand`" />")
        }
        elseif ($aType -in @("ton", "tof", "tp")) {
            $tName = $aType.ToUpperInvariant()
            $instXml = Render-InstanceXml ([string]$act.instance)
            $ptU = Add-OperandAccess ([string]$act.pt) "Time"
            $pU = Next-UId
            $partsXml.Add("      <Part Name=`"$tName`" Version=`"1.0`" UId=`"$pU`">$instXml<TemplateValue Name=`"time_type`" Type=`"Type`">Time</TemplateValue></Part>")
            Emit-Wire ($rungSources + @("<NameCon UId=`"$pU`" Name=`"IN`" />"))
            Emit-Wire @("<IdentCon UId=`"$ptU`" />", "<NameCon UId=`"$pU`" Name=`"PT`" />")

            if (-not [string]::IsNullOrWhiteSpace([string]$act.etTag)) {
                $etU = Add-OperandAccess ([string]$act.etTag) "Time"
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"ET`" />", "<IdentCon UId=`"$etU`" />")
            } else {
                $openEt = Next-UId
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"ET`" />", "<OpenCon UId=`"$openEt`" />")
            }

            if (-not [string]::IsNullOrWhiteSpace([string]$act.qCoilTag)) {
                $qOpU = Add-OperandAccess ([string]$act.qCoilTag)
                $coilU = Next-UId
                $partsXml.Add("      <Part Name=`"Coil`" UId=`"$coilU`" />")
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"Q`" />", "<NameCon UId=`"$coilU`" Name=`"in`" />")
                Emit-Wire @("<IdentCon UId=`"$qOpU`" />", "<NameCon UId=`"$coilU`" Name=`"operand`" />")
            } else {
                $openQ = Next-UId
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"Q`" />", "<OpenCon UId=`"$openQ`" />")
            }
        }
        elseif ($aType -eq "ctu") {
            $instXml = Render-InstanceXml ([string]$act.instance)
            $pvType = if ($null -ne $act.dataType) { [string]$act.dataType } else { "Int" }
            $pvU = Add-OperandAccess ([string]$act.pv) $pvType
            $pU = Next-UId
            $partsXml.Add("      <Part Name=`"CTU`" Version=`"1.0`" UId=`"$pU`">$instXml<TemplateValue Name=`"value_type`" Type=`"Type`">$pvType</TemplateValue></Part>")
            Emit-Wire ($rungSources + @("<NameCon UId=`"$pU`" Name=`"CU`" />"))

            if (-not [string]::IsNullOrWhiteSpace([string]$act.resetTag)) {
                $rOpU = Add-OperandAccess ([string]$act.resetTag)
                Emit-Wire @("<IdentCon UId=`"$rOpU`" />", "<NameCon UId=`"$pU`" Name=`"R`" />")
            } else {
                $openR = Next-UId
                Emit-Wire @("<OpenCon UId=`"$openR`" />", "<NameCon UId=`"$pU`" Name=`"R`" />")
            }
            Emit-Wire @("<IdentCon UId=`"$pvU`" />", "<NameCon UId=`"$pU`" Name=`"PV`" />")

            if (-not [string]::IsNullOrWhiteSpace([string]$act.cvTag)) {
                $cvU = Add-OperandAccess ([string]$act.cvTag) $pvType
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"CV`" />", "<IdentCon UId=`"$cvU`" />")
            } else {
                $openCv = Next-UId
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"CV`" />", "<OpenCon UId=`"$openCv`" />")
            }

            if (-not [string]::IsNullOrWhiteSpace([string]$act.qCoilTag)) {
                $qOpU = Add-OperandAccess ([string]$act.qCoilTag)
                $coilU = Next-UId
                $partsXml.Add("      <Part Name=`"Coil`" UId=`"$coilU`" />")
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"Q`" />", "<NameCon UId=`"$coilU`" Name=`"in`" />")
                Emit-Wire @("<IdentCon UId=`"$qOpU`" />", "<NameCon UId=`"$coilU`" Name=`"operand`" />")
            } else {
                $openQ = Next-UId
                Emit-Wire @("<NameCon UId=`"$pU`" Name=`"Q`" />", "<OpenCon UId=`"$openQ`" />")
            }
        }
        elseif ($aType -eq "move") {
            $dType = if ($null -ne $act.dataType) { [string]$act.dataType } else { "Int" }
            $inU = Add-OperandAccess ([string]$act.in) $dType
            $outU = Add-OperandAccess ([string]$act.out) $dType
            $pU = Next-UId
            $partsXml.Add("      <Part Name=`"Move`" UId=`"$pU`" DisabledENO=`"true`" />")
            Emit-Wire ($rungSources + @("<NameCon UId=`"$pU`" Name=`"en`" />"))
            Emit-Wire @("<IdentCon UId=`"$inU`" />", "<NameCon UId=`"$pU`" Name=`"in`" />")
            Emit-Wire @("<NameCon UId=`"$pU`" Name=`"out1`" />", "<IdentCon UId=`"$outU`" />")
        }
        elseif ($aType -in @("add", "sub", "mul", "div")) {
            $opCap = (Get-Culture).TextInfo.ToTitleCase($aType)
            $dType = if ($null -ne $act.dataType) { [string]$act.dataType } else { "Real" }
            $in1U = Add-OperandAccess ([string]$act.in1) $dType
            $in2U = Add-OperandAccess ([string]$act.in2) $dType
            $outU = Add-OperandAccess ([string]$act.out) $dType
            $pU = Next-UId
            $partsXml.Add("      <Part Name=`"$opCap`" UId=`"$pU`" DisabledENO=`"true`"><TemplateValue Name=`"Card`" Type=`"Cardinality`">2</TemplateValue><TemplateValue Name=`"SrcType`" Type=`"Type`">$dType</TemplateValue></Part>")
            Emit-Wire ($rungSources + @("<NameCon UId=`"$pU`" Name=`"en`" />"))
            Emit-Wire @("<IdentCon UId=`"$in1U`" />", "<NameCon UId=`"$pU`" Name=`"in1`" />")
            Emit-Wire @("<IdentCon UId=`"$in2U`" />", "<NameCon UId=`"$pU`" Name=`"in2`" />")
            Emit-Wire @("<NameCon UId=`"$pU`" Name=`"out`" />", "<IdentCon UId=`"$outU`" />")
        }
        elseif ($aType -in @("norm_x", "scale_x")) {
            $boxName = if ($aType -eq "norm_x") { "Norm_X" } else { "Scale_X" }
            $srcT = if ($null -ne $act.srcType) { [string]$act.srcType } else { if ($aType -eq "norm_x") { "Int" } else { "Real" } }
            $dstT = if ($null -ne $act.destType) { [string]$act.destType } else { "Real" }
            $minU = Add-OperandAccess ([string]$act.min) $srcT
            $valU = Add-OperandAccess ([string]$act.value) $srcT
            $maxU = Add-OperandAccess ([string]$act.max) $srcT
            $outU = Add-OperandAccess ([string]$act.out) $dstT
            $pU = Next-UId
            $partsXml.Add("      <Part Name=`"$boxName`" UId=`"$pU`" DisabledENO=`"true`"><TemplateValue Name=`"SrcType`" Type=`"Type`">$srcT</TemplateValue><TemplateValue Name=`"DestType`" Type=`"Type`">$dstT</TemplateValue></Part>")
            Emit-Wire ($rungSources + @("<NameCon UId=`"$pU`" Name=`"en`" />"))
            Emit-Wire @("<IdentCon UId=`"$minU`" />", "<NameCon UId=`"$pU`" Name=`"min`" />")
            Emit-Wire @("<IdentCon UId=`"$valU`" />", "<NameCon UId=`"$pU`" Name=`"value`" />")
            Emit-Wire @("<IdentCon UId=`"$maxU`" />", "<NameCon UId=`"$pU`" Name=`"max`" />")
            Emit-Wire @("<NameCon UId=`"$pU`" Name=`"out`" />", "<IdentCon UId=`"$outU`" />")
        }
        elseif ($aType -eq "call") {
            # Call FC or FB: blockName, blockType (FC|FB), instance (if FB), params: [{name, section, dataType, tag}]
            $cU = Next-UId
            $calledName = [string]$act.blockName
            $calledType = ([string]$act.blockType).ToUpperInvariant()
            $instHeader = ""
            if ($calledType -eq "FB") {
                $instHeader = Render-InstanceXml ([string]$act.instance)
            }

            $paramXmlList = New-Object System.Collections.Generic.List[string]
            Emit-Wire ($rungSources + @("<NameCon UId=`"$cU`" Name=`"en`" />"))

            foreach ($pr in @($act.params)) {
                $pName = [string]$pr.name
                $pSec = [string]$pr.section # Input | Output | InOut
                $pType = [string]$pr.dataType
                $paramXmlList.Add("<Parameter Name=`"$(Escape-Xml $pName)`" Section=`"$pSec`" Type=`"$(Escape-Xml $pType)`" />")
                if (-not [string]::IsNullOrWhiteSpace([string]$pr.tag)) {
                    $argU = Add-OperandAccess ([string]$pr.tag) $pType
                    if ($pSec -eq "Output") {
                        Emit-Wire @("<NameCon UId=`"$cU`" Name=`"$(Escape-Xml $pName)`" />", "<IdentCon UId=`"$argU`" />")
                    } else {
                        Emit-Wire @("<IdentCon UId=`"$argU`" />", "<NameCon UId=`"$cU`" Name=`"$(Escape-Xml $pName)`" />")
                    }
                } else {
                    $openP = Next-UId
                    Emit-Wire @("<NameCon UId=`"$cU`" Name=`"$(Escape-Xml $pName)`" />", "<OpenCon UId=`"$openP`" />")
                }
            }
            $paramsJoined = ($paramXmlList -join "")
            $partsXml.Add("      <Call UId=`"$cU`"><CallInfo Name=`"$(Escape-Xml $calledName)`" BlockType=`"$calledType`">$instHeader$paramsJoined</CallInfo></Call>")
        }
        else {
            throw "Network ${netIndex}: Tipo de saida/acao desconhecido: '$aType'."
        }
    }

    # --- Equipotential Wire Merger ---
    # Any two wires sharing a non-Powerrail pin (e.g. fan-out from a Contact out pin to parallel branches/coils, or Powerrail fan-out)
    # are merged into a single <Wire> without duplicate pins!
    $wireGroups = New-Object System.Collections.Generic.List[System.Collections.Generic.List[string]]
    foreach ($wLine in $wiresXml) {
        $inner = ($wLine -replace '^\s*<Wire UId="\d+">', '') -replace '</Wire>\s*$', ''
        $nodes = [regex]::Matches($inner, '<[^>]+\s*/>') | ForEach-Object { $_.Value }
        $nodeSet = New-Object System.Collections.Generic.List[string]
        foreach ($n in $nodes) { $nodeSet.Add($n) }

        # Find any existing wireGroup that shares a pin (including <Powerrail />!)
        $matchedIndices = New-Object System.Collections.Generic.List[int]
        for ($gi = 0; $gi -lt $wireGroups.Count; $gi++) {
            $grp = $wireGroups[$gi]
            foreach ($n in $nodeSet) {
                if ($grp.Contains($n)) {
                    $matchedIndices.Add($gi)
                    break
                }
            }
        }

        if ($matchedIndices.Count -eq 0) {
            $wireGroups.Add($nodeSet)
        } else {
            $primaryIdx = $matchedIndices[0]
            $primary = $wireGroups[$primaryIdx]
            foreach ($n in $nodeSet) {
                if (-not $primary.Contains($n)) { $primary.Add($n) }
            }
            # Merge any additional matched groups backwards
            for ($mi = $matchedIndices.Count - 1; $mi -ge 1; $mi--) {
                $otherIdx = $matchedIndices[$mi]
                foreach ($n in $wireGroups[$otherIdx]) {
                    if (-not $primary.Contains($n)) { $primary.Add($n) }
                }
                $wireGroups.RemoveAt($otherIdx)
            }
        }
    }

    $mergedWiresXml = New-Object System.Collections.Generic.List[string]
    foreach ($grp in $wireGroups) {
        # Ensure <Powerrail /> comes first if present
        $ordered = New-Object System.Collections.Generic.List[string]
        if ($grp.Contains("<Powerrail />")) { $ordered.Add("<Powerrail />") }
        foreach ($n in $grp) {
            if ($n -ne "<Powerrail />") { $ordered.Add($n) }
        }
        $wU = Next-UId
        $mergedWiresXml.Add("      <Wire UId=`"$wU`">$($ordered -join '')</Wire>")
    }

    $partsStr = ($partsXml -join "`r`n")
    $wiresStr = ($mergedWiresXml -join "`r`n")

    return @"
          <FlgNet xmlns="http://www.siemens.com/automation/Openness/SW/NetworkSource/FlgNet/v5">
            <Parts>
$partsStr
            </Parts>
            <Wires>
$wiresStr
            </Wires>
          </FlgNet>
"@
}

$networks = @($spec.networks)
if ($networks.Count -eq 0) {
    throw "O bloco Ladder '$blockName' deve conter pelo menos 1 network em 'networks'."
}

$compileUnitsXml = New-Object System.Collections.Generic.List[string]
$nIdx = 0
foreach ($net in $networks) {
    $nIdx++
    $nTitle = [string]$net.title
    $nComment = [string]$net.comment
    if ([string]::IsNullOrWhiteSpace($nTitle) -or [string]::IsNullOrWhiteSpace($nComment)) {
        throw "REGRA DIDATICA: A Network $nIdx do bloco '$blockName' DEVE possuir 'title' e 'comment' explicando o degrau Ladder para o eletricista/aluno!"
    }
    $flgXml = Build-FlgNetXml $net $nIdx
    $cuId = Next-HexId
    $cId = Next-HexId
    $ciId = Next-HexId
    $tId = Next-HexId
    $tiId = Next-HexId
    $compileUnitsXml.Add(@"
      <SW.Blocks.CompileUnit ID="$cuId" CompositionName="CompileUnits">
        <AttributeList>
          <NetworkSource>
$flgXml
          </NetworkSource>
          <ProgrammingLanguage>LAD</ProgrammingLanguage>
        </AttributeList>
        <ObjectList>
          <MultilingualText ID="$cId" CompositionName="Comment">
            <ObjectList>
              <MultilingualTextItem ID="$ciId" CompositionName="Items">
                <AttributeList>
                  <Culture>$Language</Culture>
                  <Text>$(Escape-Xml $nComment)</Text>
                </AttributeList>
              </MultilingualTextItem>
            </ObjectList>
          </MultilingualText>
          <MultilingualText ID="$tId" CompositionName="Title">
            <ObjectList>
              <MultilingualTextItem ID="$tiId" CompositionName="Items">
                <AttributeList>
                  <Culture>$Language</Culture>
                  <Text>$(Escape-Xml $nTitle)</Text>
                </AttributeList>
              </MultilingualTextItem>
            </ObjectList>
          </MultilingualText>
        </ObjectList>
      </SW.Blocks.CompileUnit>
"@)
}

$extraAttrs = ""
if ($blockType -eq "OB") {
    $secType = if ($null -ne $spec.secondaryType) { [string]$spec.secondaryType } else { "ProgramCycle" }
    $extraAttrs = "`r`n      <SecondaryType>$secType</SecondaryType>"
} else {
    $extraAttrs = "`r`n      <MemoryLayout>Optimized</MemoryLayout>"
}

$allNetworksStr = ($compileUnitsXml -join "`r`n")
$bCommentId = Next-HexId
$bCommentItemId = Next-HexId
$bTitleId = Next-HexId
$bTitleItemId = Next-HexId

$finalXml = @"
<?xml version="1.0" encoding="utf-8"?>
<Document>
  <Engineering version="V19" />
  <SW.Blocks.$blockType ID="0">
    <AttributeList>
      <AutoNumber>$($autoNumber.ToString().ToLowerInvariant())</AutoNumber>
      <Interface>
        <Sections xmlns="http://www.siemens.com/automation/Openness/SW/Interface/v5">
$interfaceXml
        </Sections>
      </Interface>$extraAttrs
      <Name>$(Escape-Xml $blockName)</Name>
      <Namespace />
      <Number>$blockNumber</Number>
      <ProgrammingLanguage>LAD</ProgrammingLanguage>
    </AttributeList>
    <ObjectList>
      <MultilingualText ID="$bCommentId" CompositionName="Comment">
        <ObjectList>
          <MultilingualTextItem ID="$bCommentItemId" CompositionName="Items">
            <AttributeList>
              <Culture>$Language</Culture>
              <Text>$(Escape-Xml $blockComment)</Text>
            </AttributeList>
          </MultilingualTextItem>
        </ObjectList>
      </MultilingualText>
$allNetworksStr
      <MultilingualText ID="$bTitleId" CompositionName="Title">
        <ObjectList>
          <MultilingualTextItem ID="$bTitleItemId" CompositionName="Items">
            <AttributeList>
              <Culture>$Language</Culture>
              <Text>$(Escape-Xml $blockTitle)</Text>
            </AttributeList>
          </MultilingualTextItem>
        </ObjectList>
      </MultilingualText>
    </ObjectList>
  </SW.Blocks.$blockType>
</Document>
"@

$outParent = Split-Path -Parent ([System.IO.Path]::GetFullPath($OutXmlPath))
if (-not (Test-Path $outParent)) { New-Item -ItemType Directory -Force -Path $outParent | Out-Null }
[System.IO.File]::WriteAllText($OutXmlPath, $finalXml, (New-Object System.Text.UTF8Encoding($true)))
Write-Output "XML Ladder SimaticML V19 gerado com sucesso: $OutXmlPath"
