//+------------------------------------------------------------------+
//|                                                        Accel.mq5 |
//|                                     Estrategia Accel - US100     |
//+------------------------------------------------------------------+
//| Fase 1: marcado de niveles de liquidez (fractales) en H1.        |
//| Fase 2: ruptura de una línea => permiso de trading.              |
//| Fase 3: rechazo en M5 (vela que vuelve por dentro de la línea).  |
//| Aún NO abre operaciones.                                         |
//+------------------------------------------------------------------+
#property copyright "BotaTrades"
#property version   "0.30"
#property description "Estrategia Accel - Fase 3: niveles, ruptura y rechazo en M5"

#include <Accel\Fractales.mqh>
#include <Accel\Setup.mqh>

//--- Parámetros
input group "Niveles de liquidez (fractales)"
input ENUM_TIMEFRAMES   InpTFNiveles       = PERIOD_H1;       // Temporalidad de los niveles
input int               InpVelasIzquierda  = 5;               // Velas a la izquierda del fractal
input int               InpVelasDerecha    = 5;               // Velas a la derecha (confirmación)
input int               InpVelasHistorial  = 100;             // Velas hacia atrás a analizar

input group "Ruptura"
input ENUM_MODO_RUPTURA InpModoRuptura     = RUPTURA_CIERRE;  // Cómo se confirma la ruptura
input ENUM_TIMEFRAMES   InpTFRuptura       = PERIOD_M5;       // Vela de cierre (solo modo cierre)
input double            InpDistMinRuptura  = 0.0;             // Distancia mínima tras la línea (precio)
input double            InpDistMaxRuptura  = 0.0;             // Distancia máxima tras la línea (precio, 0 = sin límite)

input group "Rechazo"
input ENUM_TIMEFRAMES   InpTFRechazo       = PERIOD_M5;       // Temporalidad de la vela de rechazo
input int               InpVelasRechazo    = 5;               // Velas máximas para el rechazo (0 = sin límite)

input group "Dibujo"
input color             InpColorMaximo     = clrTomato;       // Color nivel de máximo
input color             InpColorMinimo     = clrDodgerBlue;   // Color nivel de mínimo
input color             InpColorRoto       = clrGray;         // Color nivel roto
input bool              InpMostrarRotos    = true;            // Mostrar niveles ya rotos
input color             InpColorSetup      = clrGold;         // Color del setup activo
input color             InpColorSetupFin   = clrDarkGray;     // Color del setup cancelado

//--- Globales
CFractales  g_niveles;
CSetupAccel g_setup;
const string PREFIJO_NIVELES = "ACCEL_NIV_";
const string PREFIJO_SETUP   = "ACCEL_SET_";

//+------------------------------------------------------------------+
void ActualizarTodo()
  {
   bool cambios = g_niveles.Actualizar();
   if(g_setup.Procesar(g_niveles))
      cambios = true;
   Comment("Accel | ",g_setup.Estado());
   if(cambios)
      ChartRedraw();
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpVelasIzquierda < 1 || InpVelasDerecha < 1)
     {
      Print("Accel: las velas a la izquierda y a la derecha deben ser >= 1");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpVelasHistorial < InpVelasIzquierda + InpVelasDerecha + 1)
     {
      PrintFormat("Accel: el historial debe ser >= %d velas",InpVelasIzquierda + InpVelasDerecha + 1);
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpDistMinRuptura < 0.0 || InpDistMaxRuptura < 0.0 ||
      (InpDistMaxRuptura > 0.0 && InpDistMaxRuptura <= InpDistMinRuptura))
     {
      Print("Accel: distancias de ruptura inválidas (la máxima debe ser mayor que la mínima)");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpVelasRechazo < 0)
     {
      Print("Accel: las velas máximas para el rechazo deben ser >= 0");
      return(INIT_PARAMETERS_INCORRECT);
     }

   g_niveles.Configurar(_Symbol,InpTFNiveles,InpVelasIzquierda,InpVelasDerecha,InpVelasHistorial,
                        PREFIJO_NIVELES,InpColorMaximo,InpColorMinimo,InpColorRoto,InpMostrarRotos);
   g_niveles.ConfigurarRuptura(InpModoRuptura,InpTFRuptura,InpDistMinRuptura);
   g_setup.Configurar(_Symbol,PREFIJO_SETUP,InpDistMaxRuptura,InpTFRechazo,InpVelasRechazo,
                     InpColorSetup,InpColorSetupFin);

//--- Temporizador para dibujar aunque no lleguen ticks (mercado cerrado).
//--- En el probador no hace falta: los ticks llegan siempre.
   if(!MQLInfoInteger(MQL_TESTER))
      EventSetTimer(1);

   ActualizarTodo();
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   Comment("");
//--- En el probador se dejan los dibujos para revisarlos al terminar la prueba
   if(!MQLInfoInteger(MQL_TESTER))
     {
      g_setup.Limpiar();
      g_niveles.Limpiar();
      ChartRedraw();
     }
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   ActualizarTodo();
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   ActualizarTodo();
  }
//+------------------------------------------------------------------+
