//+------------------------------------------------------------------+
//|                                                        Accel.mq5 |
//|                                     Estrategia Accel - US100     |
//+------------------------------------------------------------------+
//| Fase 1: marcado de niveles de liquidez (fractales) en H1.        |
//| Fase 2: ruptura de una línea => permiso de trading.              |
//| Fase 3: rechazo en M5 (vela que vuelve por dentro de la línea).  |
//| Fase 4: línea de estructura (tridente) en M1.                    |
//| Fase 5: Gap en M1 y orden límite en su borde.                    |
//| Fase 6: gestión de riesgo (lote fijo o % de la cuenta).          |
//|                                                                  |
//| CÓMO ESTÁ ORGANIZADO                                             |
//|  Este archivo es el EA: define los parámetros y responde a los   |
//|  EVENTOS de MetaTrader (OnInit, OnTick...). La lógica está en:   |
//|   - Include\Accel\Fractales.mqh -> niveles y rupturas (CFractales)|
//|   - Include\Accel\EstructuraM1.mqh -> tridente en M1 (CEstructuraM1)|
//|   - Include\Accel\Gap.mqh       -> Gap (FVG) en M1 (CGapM1)        |
//|   - Include\Accel\Orden.mqh     -> orden pendiente (COrdenEntrada) |
//|   - Include\Accel\Riesgo.mqh    -> cálculo del lote (CGestorRiesgo)|
//|   - Include\Accel\Setup.mqh     -> máquina de estados (CSetupAccel)|
//|   - Include\Accel\Tipos.mqh     -> enum y struct comunes          |
//|                                                                  |
//| QUÉ ES UN EVENTO                                                 |
//|  Un EA no tiene un "main" que corre de principio a fin. MetaTrader|
//|  llama a funciones con nombres fijos cuando pasa algo:           |
//|   OnInit   -> al cargar el EA (o al cambiar parámetros/gráfica)  |
//|   OnTick   -> cada vez que llega un precio nuevo                 |
//|   OnTimer  -> cada X segundos, si se activó un temporizador      |
//|   OnDeinit -> al quitar el EA                                    |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROPIEDADES DEL PROGRAMA
//====================================================================
// #property da información sobre el programa. Se ve en la ventana de
// propiedades del EA en MetaTrader.
#property copyright   "BotaTrades"
#property version     "0.60"
#property description "Estrategia Accel - Fase 6: estrategia completa con gestión de riesgo"

//====================================================================
// SECCIÓN 2: INCLUDES
//====================================================================
// <...> busca en la carpeta MQL5\Include. La barra invertida \ separa
// carpetas, como en Windows.
#include <Accel\Fractales.mqh>
#include <Accel\Setup.mqh>

//====================================================================
// SECCIÓN 3: PARÁMETROS DE ENTRADA (inputs)
//====================================================================
// "input" crea un parámetro que el usuario puede cambiar en la ventana
// del EA y que el Strategy Tester puede OPTIMIZAR. Dentro del código
// es de solo lectura.
// - El comentario // a la derecha es el texto que se muestra en lugar
//   del nombre de la variable.
// - "input group" agrupa los parámetros con un título.
// - El prefijo "Inp" es una convención para reconocer los inputs.
// - ENUM_TIMEFRAMES es un enum de MQL5 con las temporalidades
//   (PERIOD_M1, PERIOD_M5, PERIOD_H1...). Se muestra como desplegable.

input group "Niveles de liquidez (fractales)"
input ENUM_TIMEFRAMES   InpTemporalidadNiveles   = PERIOD_H1;      // Temporalidad de los niveles
input int               InpVelasIzquierda        = 5;              // Velas a la izquierda del fractal
input int               InpVelasDerecha          = 5;              // Velas a la derecha (confirmación)
input int               InpVelasHistorial        = 100;            // Velas hacia atrás a analizar

input group "Ruptura"
input ENUM_MODO_RUPTURA InpModoRuptura           = RUPTURA_CIERRE; // Cómo se confirma la ruptura
input ENUM_TIMEFRAMES   InpTemporalidadRuptura   = PERIOD_M5;      // Vela de cierre (solo modo cierre)
input double            InpDistanciaMinRuptura   = 0.0;            // Distancia mínima tras la línea (precio)
input double            InpDistanciaMaxRuptura   = 0.0;            // Distancia máxima tras la línea (precio, 0 = sin límite)

input group "Rechazo"
input ENUM_TIMEFRAMES   InpTemporalidadRechazo   = PERIOD_M5;      // Temporalidad de la vela de rechazo
input int               InpVelasVentanaRechazo   = 5;              // Velas máximas para el rechazo (0 = sin límite)

input group "Estructura (tridente)"
input ENUM_TIMEFRAMES   InpTemporalidadEstructura   = PERIOD_M1;   // Temporalidad del tridente
input int               InpVelasIzquierdaEstructura = 1;           // Velas a la izquierda del tridente
input int               InpVelasDerechaEstructura   = 1;           // Velas a la derecha (confirmación)
input int               InpVelasBusquedaEstructura  = 30;          // Velas hacia atrás donde buscar el tridente

input group "Gap y entrada"
input double              InpTamanoMinimoGap      = 0.0;                // Tamaño mínimo del Gap (precio)
input ENUM_MODO_STOP_LOSS InpModoStopLoss         = SL_BORDE_GAP;       // Dónde va el Stop Loss
input double              InpMargenStopLoss       = 0.0;                // Margen extra del Stop Loss (precio)
input double              InpRatioBeneficio       = 2.0;                // Take Profit = riesgo x ratio (2 = 1:2)
input double              InpHorasCaducidadOrden  = 5.0;                // Horas para que caduque la orden (0 = nunca)

input group "Gestión de riesgo"
input ENUM_MODO_RIESGO    InpModoRiesgo           = RIESGO_PORCENTAJE;  // Modo de riesgo
input double              InpPorcentajeRiesgo     = 1.0;                // Riesgo por operación (% de la cuenta)
input ENUM_BASE_RIESGO    InpBaseRiesgo           = BASE_BALANCE;       // Base del porcentaje
input double              InpLoteFijo             = 0.10;               // Lote fijo (modo lote fijo)
input double              InpLoteMaximo           = 1.0;                // Tope de lote propio (0 = solo el del broker)

input group "Ejecución"
input bool                InpEnviarOrdenes        = true;               // Enviar órdenes al broker (false = simulado)
input ulong               InpNumeroMagico         = 260001;             // Número mágico de las órdenes del EA

input group "Dibujo"
input color             InpColorMaximo           = clrTomato;      // Color nivel de máximo
input color             InpColorMinimo           = clrDodgerBlue;  // Color nivel de mínimo
input color             InpColorRoto             = clrGray;        // Color nivel roto
input bool              InpMostrarRotos          = true;           // Mostrar niveles ya rotos
input color             InpColorSetupActivo      = clrGold;        // Color del setup activo
input color             InpColorSetupCancelado   = clrDarkGray;    // Color del setup cancelado
input color             InpColorEstructura       = clrMediumOrchid;// Color de la línea de estructura
input color             InpColorGap              = clrLightSkyBlue;// Color del Gap
input color             InpColorEntrada          = clrOrange;      // Color de la línea de entrada
input color             InpColorStopLoss         = clrRed;         // Color del Stop Loss
input color             InpColorTakeProfit       = clrLimeGreen;   // Color del Take Profit

//====================================================================
// SECCIÓN 4: VARIABLES GLOBALES
//====================================================================
// Se declaran fuera de cualquier función, así que viven mientras el EA
// esté cargado y todas las funciones pueden usarlas.
// Convención: prefijo "g_" para globales.
// Al declarar un objeto de clase (CFractales g_niveles;) se crea el
// objeto y se ejecuta su constructor automáticamente.
CFractales   g_niveles;    // Detector de niveles y rupturas
CSetupAccel  g_setup;      // Máquina de estados de la estrategia

//--- Constantes: "const" impide cambiarlas después.
//--- Los prefijos permiten borrar de una vez todos los objetos de cada módulo.
const string PREFIJO_OBJETOS_NIVELES = "ACCEL_NIV_";
const string PREFIJO_OBJETOS_SETUP   = "ACCEL_SET_";

//====================================================================
// SECCIÓN 5: FUNCIÓN AUXILIAR
//====================================================================

//+------------------------------------------------------------------+
//| Hace todo el trabajo de un tick. Se llama desde OnTick y OnTimer |
//| para no repetir el mismo código en los dos sitios.               |
//+------------------------------------------------------------------+
void ActualizarEstrategia()
  {
//--- 1) Niveles: fractales nuevos y rupturas
   bool hayCambios = g_niveles.Actualizar();

//--- 2) Máquina de estados: usa las rupturas detectadas en el paso 1
   if(g_setup.Procesar(g_niveles))
      hayCambios = true;

//--- Comment escribe texto en la esquina superior izquierda de la gráfica
   Comment("Accel | ",g_setup.TextoEstado());

//--- ChartRedraw fuerza el redibujado. Solo se llama si algo cambió,
//--- porque redibujar en cada tick consume recursos sin necesidad.
   if(hayCambios)
      ChartRedraw();
  }

//====================================================================
// SECCIÓN 6: EVENTOS DEL EA
//====================================================================

//+------------------------------------------------------------------+
//| OnInit: al cargar el EA.                                         |
//| Devuelve INIT_SUCCEEDED si todo está bien. Si devuelve           |
//| INIT_PARAMETERS_INCORRECT, MetaTrader no arranca el EA (y el     |
//| optimizador descarta esa combinación de parámetros).             |
//+------------------------------------------------------------------+
int OnInit()
  {
//--- VALIDACIÓN DE PARÁMETROS ---------------------------------------
   if(InpVelasIzquierda < 1 || InpVelasDerecha < 1)
     {
      Print("Accel: las velas a la izquierda y a la derecha deben ser >= 1");
      return(INIT_PARAMETERS_INCORRECT);
     }

   const int velasMinimasFractal = InpVelasIzquierda + InpVelasDerecha + 1;
   if(InpVelasHistorial < velasMinimasFractal)
     {
      PrintFormat("Accel: el historial debe ser >= %d velas",velasMinimasFractal);
      return(INIT_PARAMETERS_INCORRECT);
     }

   const bool distanciasNegativas   = (InpDistanciaMinRuptura < 0.0 || InpDistanciaMaxRuptura < 0.0);
   const bool maximaNoSuperaMinima  = (InpDistanciaMaxRuptura > 0.0 && InpDistanciaMaxRuptura <= InpDistanciaMinRuptura);
   if(distanciasNegativas || maximaNoSuperaMinima)
     {
      Print("Accel: distancias de ruptura inválidas (la máxima debe ser mayor que la mínima)");
      return(INIT_PARAMETERS_INCORRECT);
     }

   if(InpVelasVentanaRechazo < 0)
     {
      Print("Accel: las velas máximas para el rechazo deben ser >= 0");
      return(INIT_PARAMETERS_INCORRECT);
     }

   if(InpVelasIzquierdaEstructura < 1 || InpVelasDerechaEstructura < 1)
     {
      Print("Accel: las velas del tridente (izquierda y derecha) deben ser >= 1");
      return(INIT_PARAMETERS_INCORRECT);
     }

   const int velasMinimasTridente = InpVelasIzquierdaEstructura + InpVelasDerechaEstructura + 1;
   if(InpVelasBusquedaEstructura < velasMinimasTridente)
     {
      PrintFormat("Accel: la búsqueda del tridente debe ser >= %d velas",velasMinimasTridente);
      return(INIT_PARAMETERS_INCORRECT);
     }

   if(InpTamanoMinimoGap < 0.0 || InpMargenStopLoss < 0.0 || InpHorasCaducidadOrden < 0.0)
     {
      Print("Accel: el tamaño del Gap, el margen del SL y la caducidad no pueden ser negativos");
      return(INIT_PARAMETERS_INCORRECT);
     }

   if(InpRatioBeneficio <= 0.0)
     {
      Print("Accel: el ratio de beneficio debe ser mayor que 0");
      return(INIT_PARAMETERS_INCORRECT);
     }

//--- Solo se valida el parámetro del modo elegido: así, en lote fijo, el
//--- porcentaje puede quedar con cualquier valor sin bloquear el EA.
   if(InpModoRiesgo == RIESGO_LOTE_FIJO && InpLoteFijo <= 0.0)
     {
      Print("Accel: el lote fijo debe ser mayor que 0");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpModoRiesgo == RIESGO_PORCENTAJE && (InpPorcentajeRiesgo <= 0.0 || InpPorcentajeRiesgo > 100.0))
     {
      Print("Accel: el porcentaje de riesgo debe estar entre 0 y 100");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpLoteMaximo < 0.0)
     {
      Print("Accel: el tope de lote no puede ser negativo");
      return(INIT_PARAMETERS_INCORRECT);
     }

//--- CONFIGURACIÓN DE LOS MÓDULOS -----------------------------------
//--- _Symbol es una variable predefinida: el símbolo de la gráfica donde
//--- está el EA (ej. "US100").
   g_niveles.Configurar(_Symbol,InpTemporalidadNiveles,InpVelasIzquierda,InpVelasDerecha,InpVelasHistorial,
                        PREFIJO_OBJETOS_NIVELES,InpColorMaximo,InpColorMinimo,InpColorRoto,InpMostrarRotos);
   g_niveles.ConfigurarRuptura(InpModoRuptura,InpTemporalidadRuptura,InpDistanciaMinRuptura);
   g_setup.Configurar(_Symbol,PREFIJO_OBJETOS_SETUP,InpDistanciaMaxRuptura,InpTemporalidadRechazo,
                      InpVelasVentanaRechazo,InpColorSetupActivo,InpColorSetupCancelado);
//--- Se llama DESPUÉS de g_setup.Configurar, porque usa el símbolo y el
//--- color de cancelado que Configurar acaba de guardar.
   g_setup.ConfigurarEstructura(InpTemporalidadEstructura,InpVelasIzquierdaEstructura,
                                InpVelasDerechaEstructura,InpVelasBusquedaEstructura,InpColorEstructura);
//--- Y esta DESPUÉS de ConfigurarEstructura: el Gap usa su temporalidad (M1).
   g_setup.ConfigurarEntrada(InpTamanoMinimoGap,InpColorGap,InpModoStopLoss,InpMargenStopLoss,
                             InpRatioBeneficio,InpHorasCaducidadOrden,InpNumeroMagico,
                             InpEnviarOrdenes,InpColorEntrada,InpColorStopLoss,InpColorTakeProfit);
   g_setup.ConfigurarRiesgo(InpModoRiesgo,InpLoteFijo,InpPorcentajeRiesgo,InpBaseRiesgo,InpLoteMaximo);

//--- Resumen del modo de riesgo en el terminal al arrancar
   if(InpModoRiesgo == RIESGO_LOTE_FIJO)
      PrintFormat("Accel: gestión de riesgo = lote fijo %.2f",InpLoteFijo);
   else
      PrintFormat("Accel: gestión de riesgo = %.2f %% del %s por operación (tope %.2f lotes)",
                  InpPorcentajeRiesgo,InpBaseRiesgo == BASE_BALANCE ? "balance" : "equity",InpLoteMaximo);

//--- TEMPORIZADOR ------------------------------------------------------
//--- Con el mercado cerrado no llegan ticks y OnTick no se ejecuta.
//--- EventSetTimer(1) llama a OnTimer cada segundo para poder dibujar igual.
//--- MQLInfoInteger(MQL_TESTER) es true si corremos en el Strategy Tester,
//--- donde no hace falta (los ticks llegan siempre).
   if(!MQLInfoInteger(MQL_TESTER))
      EventSetTimer(1);

   ActualizarEstrategia();
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| OnDeinit: al quitar el EA.                                       |
//| "motivo" indica por qué (se quitó, cambió la gráfica, etc.).     |
//+------------------------------------------------------------------+
void OnDeinit(const int motivo)
  {
   EventKillTimer();   // Detiene el temporizador
   Comment("");        // Borra el texto de la esquina

//--- En el probador se dejan los dibujos para revisarlos al terminar la prueba.
//--- Fuera del probador, Limpiar también borra la orden pendiente si la hay.
   if(!MQLInfoInteger(MQL_TESTER))
     {
      g_setup.Limpiar();
      g_niveles.Limpiar();
      ChartRedraw();
     }
  }

//+------------------------------------------------------------------+
//| OnTick: cada vez que llega un precio nuevo del símbolo.          |
//+------------------------------------------------------------------+
void OnTick()
  {
   ActualizarEstrategia();
  }

//+------------------------------------------------------------------+
//| OnTimer: cada segundo (solo fuera del probador).                 |
//+------------------------------------------------------------------+
void OnTimer()
  {
   ActualizarEstrategia();
  }
//+------------------------------------------------------------------+
