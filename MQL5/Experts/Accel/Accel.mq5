//+------------------------------------------------------------------+
//|                                                        Accel.mq5 |
//|                                     Estrategia Accel - US100     |
//+------------------------------------------------------------------+
//| Fase 1: marcado de niveles de liquidez (fractales) en H1.        |
//| Aún NO abre operaciones.                                         |
//+------------------------------------------------------------------+
#property copyright "BotaTrades"
#property version   "0.10"
#property description "Estrategia Accel - Fase 1: marcado de niveles de liquidez (fractales)"

#include <Accel\Fractales.mqh>

//--- Parámetros
input group "Niveles de liquidez (fractales)"
input ENUM_TIMEFRAMES InpTFNiveles       = PERIOD_H1;   // Temporalidad de los niveles
input int             InpVelasIzquierda  = 5;           // Velas a la izquierda del fractal
input int             InpVelasDerecha    = 5;           // Velas a la derecha (confirmación)
input int             InpVelasHistorial  = 100;         // Velas hacia atrás a analizar

input group "Dibujo"
input color           InpColorMaximo     = clrTomato;      // Color nivel de máximo
input color           InpColorMinimo     = clrDodgerBlue;  // Color nivel de mínimo
input color           InpColorBarrido    = clrGray;        // Color nivel barrido
input bool            InpMostrarBarridos = true;           // Mostrar niveles ya barridos

//--- Globales
CFractales g_niveles;
const string PREFIJO = "ACCEL_NIV_";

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

   g_niveles.Configurar(_Symbol,InpTFNiveles,InpVelasIzquierda,InpVelasDerecha,InpVelasHistorial,
                        PREFIJO,InpColorMaximo,InpColorMinimo,InpColorBarrido,InpMostrarBarridos);

//--- Temporizador para dibujar aunque no lleguen ticks (mercado cerrado).
//--- En el probador no hace falta: los ticks llegan siempre.
   if(!MQLInfoInteger(MQL_TESTER))
      EventSetTimer(1);

   if(g_niveles.Actualizar())
      ChartRedraw();
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
//--- En el probador se dejan los dibujos para revisarlos al terminar la prueba
   if(!MQLInfoInteger(MQL_TESTER))
     {
      g_niveles.Limpiar();
      ChartRedraw();
     }
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   if(g_niveles.Actualizar())
      ChartRedraw();
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   if(g_niveles.Actualizar())
      ChartRedraw();
  }
//+------------------------------------------------------------------+
