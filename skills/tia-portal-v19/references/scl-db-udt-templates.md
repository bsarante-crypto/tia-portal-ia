# Templates Comentados de Fontes Externas (`.udt`, `.db`, `.scl`) — TIA Portal V19

Para **Tipos de Dados de Usuário (`UDT`)**, **Blocos de Dados Globais (`Global DB`)** e **lógica algorítmica/matemática em `SCL`**, o comando `TiaOpennessCli.exe import-source` gera blocos nativos do TIA Portal V19 diretamente a partir de arquivos texto UTF-8 (`.udt`, `.db`, `.scl`), preservando **100% dos comentários de variáveis e de código**!

> **Atenção:** Um `UDT` ou `Global DB` criado via `.udt` / `.db` pode (e deve!) ser usado normalmente dentro dos seus blocos **Ladder (LAD)**! Essa é a melhor prática industrial: criar `UDTs` e `Global DBs` estruturados via `import-source` e usá-los nos contatos/caixas dos blocos **Ladder**!

---

## 1. PLC Data Type / UDT (`.udt`)

Salve com extensão `.udt` (codificação UTF-8) e importe com `TiaOpennessCli.exe import-source`:

```iecst
TYPE "udtDadosMotor"
TITLE = Estrutura Padrao de Comando e Diagnostico de Motor
// Agrupa comandos, status, horimetro e falhas de um motor industrial para uso no CLP e IHM.
VERSION : 0.1
   STRUCT
      bCmdLigaManual : Bool := FALSE;   // Comando Liga via IHM em modo manual (1 = Pulso Liga)
      bCmdDesligaManual : Bool := FALSE;   // Comando Desliga via IHM em modo manual (1 = Pulso Desliga)
      bModoAutomatico : Bool := FALSE;   // Selecao de modo de operacao (0 = Manual, 1 = Automatico)
      bStatusLigado : Bool := FALSE;   // Retorno de motor acionado pelo contator K1 (1 = Em marcha)
      bFalhaTermica : Bool := FALSE;   // Alarme de sobrecarga no rele termico FT (1 = Em falha)
      rCorrenteAmperes : Real := 0.0;   // Corrente instantanea medida do motor (A)
      diHorasOperacao : DInt := 0;   // Horimetro acumulado de funcionamento do motor (horas)
   END_STRUCT;

END_TYPE
```

---

## 2. Global Data Block (`.db`)

Salve com extensão `.db` (codificação UTF-8). Se referenciar uma `UDT`, importe a `.udt` **antes** do `.db`!

```iecst
DATA_BLOCK "DB_Motores"
TITLE = Banco de Dados Global dos Motores da Linha 1
// Armazena os estados, parametros e diagnosticos dos motores da linha de producao.
{ S7_Optimized_Access := 'TRUE' }
VERSION : 0.1
NON_RETAIN
   VAR
      MotorEsteira : "udtDadosMotor";   // Dados completos de comando e supervisao do Motor M1 da Esteira
      MotorMisturador : "udtDadosMotor";   // Dados completos de comando e supervisao do Motor M2 do Misturador
      tTempoAtrasoPartida : Time := T#3s;   // Tempo parametrizado de alarme sonoro antes de partir a esteira
      iTotalPecasProduzidas { S7_SetPoint := 'True' } : Int := 0;   // Contador geral de pecas produzidas no turno atual
   END_VAR

BEGIN
   tTempoAtrasoPartida := T#3s;
END_DATA_BLOCK
```

---

## 3. Function Block (`FB`) ou Function (`FC`) em SCL (`.scl`)

Use `.scl` quando o usuário pedir explicitamente **SCL** ou para cálculos matemáticos/arrays/máquinas de estado complexas chamadas por um bloco principal em Ladder:

```iecst
FUNCTION_BLOCK "FB_CalculoNivelTanque"
TITLE = Calculo de Volume Cilindrico e Alarmes de Tanque
{ S7_Optimized_Access := 'TRUE' }
VERSION : 0.1
// Converte a entrada analogica (0..27648) de altura de coluna liquida em litros e gera alarmes de nivel.
   VAR_INPUT
      i_iwCanalAnalogico : Int;   // Leitura bruta do cartao analogico 4..20mA (0 a 27648)
      i_rAlturaMaxMetros : Real := 4.0;   // Altura util correspondente a 20mA (metros)
      i_rRaioTanqueMetros : Real := 1.5;   // Raio interno do tanque cilindrico vertical (metros)
      i_rLimiteNivelAlto : Real := 85.0;   // Percentual (%) para alarme de nivel alto
   END_VAR

   VAR_OUTPUT
      q_rNivelPercentual : Real;   // Nivel atual do tanque em percentual (0.0 a 100.0%)
      q_rVolumeLitros : Real;   // Volume calculado armazenado no tanque (Litros)
      q_bErroFioPartido : Bool;   // Indica falha de sinal analogico fora de faixa (< -320 ou > 32511)
      q_bAlarmeNivelAlto : Bool;   // Indica que o nivel atingiu ou superou o limite de nivel alto
   END_VAR

   VAR_TEMP
      tmp_rFatorNorm : Real;   // Fator normalizado entre 0.0 e 1.0
      tmp_rAlturaAtual : Real;   // Altura calculada da coluna de liquido (metros)
   END_VAR

   VAR CONSTANT
      PI : Real := 3.141593;   // Constante matematica Pi para area da base circular
      RAW_MAX : Real := 27648.0;   // Valor nominal de fundo de escala analogico Siemens S7-1200/1500
   END_VAR

BEGIN
   REGION 1. Diagnostico de Falha do Canal Analogico (Fio Partido / Overflow)
      // Nos cartoes S7-1200/1500, valores acima de 32511 indicam overflow e abaixo de -4864 fio partido em 4..20mA
      IF (#i_iwCanalAnalogico < -320) OR (#i_iwCanalAnalogico > 32511) THEN
         #q_bErroFioPartido := TRUE;
         #q_rNivelPercentual := 0.0;
         #q_rVolumeLitros := 0.0;
         #q_bAlarmeNivelAlto := FALSE;
         RETURN;
      END_IF;
      #q_bErroFioPartido := FALSE;
   END_REGION

   REGION 2. Normalizacao e Calculo do Volume em Litros
      // Limita o fator normalizado entre 0.0 e 1.0 para evitar leituras negativas por oscilacao em 4mA
      #tmp_rFatorNorm := INT_TO_REAL(#i_iwCanalAnalogico) / #RAW_MAX;
      IF #tmp_rFatorNorm < 0.0 THEN
         #tmp_rFatorNorm := 0.0;
      ELSIF #tmp_rFatorNorm > 1.0 THEN
         #tmp_rFatorNorm := 1.0;
      END_IF;

      #q_rNivelPercentual := #tmp_rFatorNorm * 100.0;
      #tmp_rAlturaAtual := #tmp_rFatorNorm * #i_rAlturaMaxMetros;

      // Volume (m3) = Pi * R^2 * h -> multiplica por 1000.0 para converter m3 em Litros
      #q_rVolumeLitros := #PI * (#i_rRaioTanqueMetros * #i_rRaioTanqueMetros) * #tmp_rAlturaAtual * 1000.0;
   END_REGION

   REGION 3. Supervisao de Alarme de Nivel Alto
      #q_bAlarmeNivelAlto := (#q_rNivelPercentual >= #i_rLimiteNivelAlto);
   END_REGION
END_FUNCTION_BLOCK
```
