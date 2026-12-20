//+------------------------------------------------------------------+
//|                                                        Orden.mqh |
//|                    Estrategia Accel - Orden de entrada pendiente |
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  Coloca la orden LÍMITE en el borde del Gap con su Stop Loss y   |
//|  Take Profit, la vigila y la anula si el setup se cancela,       |
//|  mostrando el motivo en la pestaña "Expertos" del terminal.      |
//|                                                                  |
//| ÓRDENES LÍMITE                                                   |
//|  Una orden límite se ejecuta cuando el precio VUELVE a un nivel  |
//|  mejor que el actual:                                            |
//|   - SELL LIMIT: por ENCIMA del precio actual (vendemos más caro).|
//|   - BUY LIMIT:  por DEBAJO del precio actual (compramos barato). |
//|  Es justo lo que queremos: tras romper la estructura, el precio  |
//|  está lejos del Gap y la orden espera a que regrese a su borde.  |
//|                                                                  |
//| MODO SIMULADO                                                    |
//|  Con "enviar órdenes" desactivado no se envía nada al broker:    |
//|  solo se dibuja la orden y se detecta cuándo el precio llega.    |
//|                                                                  |
//| IMPORTANTE: el lote es FIJO de forma provisional. Se sustituirá  |
//| por el cálculo de la gestión de riesgo en la siguiente fase.     |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN E INCLUDES
//====================================================================
#ifndef ACCEL_ORDEN_MQH
#define ACCEL_ORDEN_MQH

#include "Tipos.mqh"

//--- CTrade es la clase de la librería estándar de MQL5 para operar.
//--- Envuelve la función de bajo nivel OrderSend y su struct
//--- MqlTradeRequest, que son mucho más largas de rellenar a mano.
#include <Trade\Trade.mqh>

//====================================================================
// SECCIÓN 2: TIPOS DE ESTE MÓDULO
//====================================================================

//--- Resultado de revisar la orden en cada tick
enum ENUM_RESULTADO_ORDEN
  {
   ORDEN_NINGUNA   = 0,   // No hay orden
   ORDEN_PENDIENTE = 1,   // Sigue esperando
   ORDEN_EJECUTADA = 2,   // El precio llegó: entrada activada
   ORDEN_CANCELADA = 3    // Desapareció sin ejecutarse (borrada a mano, rechazada...)
  };

//====================================================================
// SECCIÓN 3: DECLARACIÓN DE LA CLASE
//====================================================================
class COrdenEntrada
  {
private:
   CTrade            m_operador;            // Objeto de la librería estándar que envía las órdenes

   //--- Configuración
   string            m_simbolo;
   ulong             m_numeroMagico;        // Identifica las órdenes de este EA
   double            m_loteFijo;
   double            m_ratioBeneficio;      // TP = riesgo x ratio (2.0 = 1:2)
   bool              m_enviarOrdenes;       // false = modo simulado
   color             m_colorEntrada;
   color             m_colorStopLoss;
   color             m_colorTakeProfit;
   color             m_colorCancelado;

   //--- Estado
   bool              m_activa;
   ENUM_DIRECCION    m_direccion;
   ulong             m_ticket;              // Número de la orden en el broker (0 en modo simulado)
   double            m_precioEntrada;
   double            m_precioStopLoss;
   double            m_precioTakeProfit;
   datetime          m_tiempoColocacion;
   string            m_nombreBase;

   double            NormalizarPrecio(const double precio) const;
   double            NormalizarLote(const double lote) const;
   bool              HayPosicionAbierta() const;
   void              DibujarNiveles(const bool prolongar,const bool cancelada);
   void              DibujarLinea(const string sufijo,const double precio,const color colorLinea,
                                  const bool prolongar,const string tooltip);

public:
                     COrdenEntrada();
                    ~COrdenEntrada() {}

   void              Configurar(const string simbolo,const ulong numeroMagico,const double loteFijo,
                                const double ratioBeneficio,const bool enviarOrdenes,
                                const color colorEntrada,const color colorStopLoss,
                                const color colorTakeProfit,const color colorCancelado);
   bool              Colocar(const ENUM_DIRECCION direccion,const double precioEntrada,
                             const double precioStopLoss,const string nombreBaseObjetos);
   ENUM_RESULTADO_ORDEN Revisar();
   void              Cancelar(const string motivo);

   //--- Consultas
   bool              Activa() const           { return m_activa; }
   double            PrecioEntrada() const    { return m_precioEntrada; }
   double            PrecioStopLoss() const   { return m_precioStopLoss; }
   double            PrecioTakeProfit() const { return m_precioTakeProfit; }
   datetime          TiempoColocacion() const { return m_tiempoColocacion; }
  };

//====================================================================
// SECCIÓN 4: CONSTRUCTOR Y CONFIGURACIÓN
//====================================================================
COrdenEntrada::COrdenEntrada() : m_simbolo(""),
                                 m_numeroMagico(0),
                                 m_loteFijo(0.1),
                                 m_ratioBeneficio(2.0),
                                 m_enviarOrdenes(true),
                                 m_colorEntrada(clrOrange),
                                 m_colorStopLoss(clrRed),
                                 m_colorTakeProfit(clrLimeGreen),
                                 m_colorCancelado(clrDarkGray),
                                 m_activa(false),
                                 m_direccion(DIR_NINGUNA),
                                 m_ticket(0),
                                 m_precioEntrada(0.0),
                                 m_precioStopLoss(0.0),
                                 m_precioTakeProfit(0.0),
                                 m_tiempoColocacion(0),
                                 m_nombreBase("")
  {
  }

//+------------------------------------------------------------------+
void COrdenEntrada::Configurar(const string simbolo,const ulong numeroMagico,const double loteFijo,
                               const double ratioBeneficio,const bool enviarOrdenes,
                               const color colorEntrada,const color colorStopLoss,
                               const color colorTakeProfit,const color colorCancelado)
  {
   m_simbolo         = simbolo;
   m_numeroMagico    = numeroMagico;
   m_loteFijo        = loteFijo;
   m_ratioBeneficio  = ratioBeneficio;
   m_enviarOrdenes   = enviarOrdenes;
   m_colorEntrada    = colorEntrada;
   m_colorStopLoss   = colorStopLoss;
   m_colorTakeProfit = colorTakeProfit;
   m_colorCancelado  = colorCancelado;

//--- El número mágico se graba en cada orden. Sirve para que el EA
//--- reconozca SUS órdenes y posiciones y no toque las manuales ni las
//--- de otros EAs en la misma cuenta.
   m_operador.SetExpertMagicNumber(m_numeroMagico);
//--- Tipo de ejecución (FOK, IOC, Return) que acepta el símbolo en este broker
   m_operador.SetTypeFillingBySymbol(m_simbolo);
  }

//====================================================================
// SECCIÓN 5: AJUSTES PARA EL BROKER
//====================================================================

//+------------------------------------------------------------------+
//| El precio de una orden debe ser múltiplo del "tick size" del     |
//| símbolo (el mínimo movimiento de precio). Si no, el broker la    |
//| rechaza con "invalid price".                                     |
//+------------------------------------------------------------------+
double COrdenEntrada::NormalizarPrecio(const double precio) const
  {
   const double tamanoTick     = SymbolInfoDouble(m_simbolo,SYMBOL_TRADE_TICK_SIZE);
   const int    digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   double precioAjustado = precio;
   if(tamanoTick > 0.0)
      precioAjustado = MathRound(precio / tamanoTick) * tamanoTick;   // Redondea al tick más cercano
//--- NormalizeDouble quita los decimales "basura" de la aritmética de coma flotante
   return(NormalizeDouble(precioAjustado,digitosSimbolo));
  }

//+------------------------------------------------------------------+
//| El lote debe estar entre el mínimo y el máximo del símbolo y ser |
//| múltiplo del "paso" de volumen (p. ej. 0.01).                    |
//+------------------------------------------------------------------+
double COrdenEntrada::NormalizarLote(const double lote) const
  {
   const double loteMinimo = SymbolInfoDouble(m_simbolo,SYMBOL_VOLUME_MIN);
   const double loteMaximo = SymbolInfoDouble(m_simbolo,SYMBOL_VOLUME_MAX);
   const double pasoLote   = SymbolInfoDouble(m_simbolo,SYMBOL_VOLUME_STEP);

   double loteAjustado = lote;
   if(pasoLote > 0.0)
      loteAjustado = MathFloor(lote / pasoLote) * pasoLote;   // Hacia abajo: nunca más de lo pedido
   loteAjustado = MathMax(loteAjustado,loteMinimo);
   loteAjustado = MathMin(loteAjustado,loteMaximo);
   return(NormalizeDouble(loteAjustado,8));
  }

//+------------------------------------------------------------------+
//| ¿Ya hay una posición abierta de este EA en este símbolo?         |
//| Recorre las posiciones abiertas de la cuenta.                    |
//+------------------------------------------------------------------+
bool COrdenEntrada::HayPosicionAbierta() const
  {
   for(int posicion = PositionsTotal() - 1; posicion >= 0; posicion--)
     {
      //--- PositionGetSymbol(i) selecciona la posición i y devuelve su símbolo.
      //--- Después, PositionGetInteger lee datos de la posición seleccionada.
      if(PositionGetSymbol(posicion) == m_simbolo &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == m_numeroMagico)
         return(true);
     }
   return(false);
  }

//====================================================================
// SECCIÓN 6: COLOCAR, REVISAR Y CANCELAR
//====================================================================

//+------------------------------------------------------------------+
//| Coloca la orden límite. Devuelve true si quedó colocada.         |
//+------------------------------------------------------------------+
bool COrdenEntrada::Colocar(const ENUM_DIRECCION direccion,const double precioEntrada,
                            const double precioStopLoss,const string nombreBaseObjetos)
  {
//--- CONTROL: solo una orden a la vez
   if(m_activa)
      return(false);

   const bool   esVenta        = (direccion == DIR_VENTA);
   const int    digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   const double entrada        = NormalizarPrecio(precioEntrada);
   const double stopLoss       = NormalizarPrecio(precioStopLoss);

//--- CÁLCULO DEL TAKE PROFIT -----------------------------------------
//--- riesgo = distancia entre la entrada y el Stop Loss.
//--- TP = entrada +/- riesgo x ratio (con ratio 2 => relación 1:2).
   const double riesgo = esVenta ? (stopLoss - entrada) : (entrada - stopLoss);

//--- CONTROL: el Stop Loss debe estar del lado correcto de la entrada
   if(riesgo <= 0.0)
     {
      PrintFormat("Accel: orden no colocada, el Stop Loss %s no queda %s de la entrada %s",
                  DoubleToString(stopLoss,digitosSimbolo),esVenta ? "por encima" : "por debajo",
                  DoubleToString(entrada,digitosSimbolo));
      return(false);
     }
   const double takeProfit = NormalizarPrecio(esVenta ? entrada - riesgo * m_ratioBeneficio
                                                      : entrada + riesgo * m_ratioBeneficio);

//--- RECUPERACIÓN DE DATOS: precios actuales
//--- Una venta se ejecuta al Bid; una compra, al Ask.
   const double precioBid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   const double precioAsk = SymbolInfoDouble(m_simbolo,SYMBOL_ASK);

//--- CONTROL: una orden límite debe estar "por delante" del precio actual.
//--- Si el precio ya volvió al borde del Gap, la orden límite no es válida.
   if((esVenta && entrada <= precioBid) || (!esVenta && entrada >= precioAsk))
     {
      PrintFormat("Accel: orden no colocada, el precio ya alcanzó la entrada %s",
                  DoubleToString(entrada,digitosSimbolo));
      return(false);
     }

//--- CONTROL: distancia mínima que exige el broker (Stops Level).
//--- SYMBOL_TRADE_STOPS_LEVEL viene en PUNTOS; se pasa a precio con SYMBOL_POINT.
   const double distanciaMinimaBroker = (double)SymbolInfoInteger(m_simbolo,SYMBOL_TRADE_STOPS_LEVEL) *
                                        SymbolInfoDouble(m_simbolo,SYMBOL_POINT);
   const double distanciaAlPrecio     = esVenta ? (entrada - precioBid) : (precioAsk - entrada);
   const double distanciaTakeProfit   = MathAbs(entrada - takeProfit);
   if(distanciaAlPrecio < distanciaMinimaBroker || riesgo < distanciaMinimaBroker ||
      distanciaTakeProfit < distanciaMinimaBroker)
     {
      PrintFormat("Accel: orden no colocada, no respeta la distancia mínima del broker (%s)",
                  DoubleToString(distanciaMinimaBroker,digitosSimbolo));
      return(false);
     }

//--- ENVÍO AL BROKER (solo en modo real) ------------------------------
   ulong ticket = 0;
   if(m_enviarOrdenes)
     {
      //--- CONTROL: no abrir otra si ya hay una posición de este EA
      if(HayPosicionAbierta())
        {
         Print("Accel: orden no colocada, ya hay una posición abierta de este EA");
         return(false);
        }

      const double lote = NormalizarLote(m_loteFijo);
      //--- SellLimit / BuyLimit(volumen, precio, símbolo, SL, TP, tipo de vencimiento,
      //---                     fecha de vencimiento, comentario)
      //--- ORDER_TIME_GTC = "Good Till Cancelled": válida hasta que se cancele.
      const bool enviada = esVenta
                           ? m_operador.SellLimit(lote,entrada,m_simbolo,stopLoss,takeProfit,ORDER_TIME_GTC,0,"Accel")
                           : m_operador.BuyLimit(lote,entrada,m_simbolo,stopLoss,takeProfit,ORDER_TIME_GTC,0,"Accel");

      //--- ResultOrder() = ticket de la orden creada.
      //--- ResultRetcode() = código de respuesta del servidor (10009 = hecho).
      ticket = m_operador.ResultOrder();
      if(!enviada || ticket == 0)
        {
         PrintFormat("Accel: el broker rechazó la orden (código %u: %s)",
                     m_operador.ResultRetcode(),m_operador.ResultRetcodeDescription());
         return(false);
        }
     }

//--- CAMBIO DE ESTADO: orden colocada --------------------------------
   m_activa           = true;
   m_direccion        = direccion;
   m_ticket           = ticket;
   m_precioEntrada    = entrada;
   m_precioStopLoss   = stopLoss;
   m_precioTakeProfit = takeProfit;
   m_tiempoColocacion = TimeCurrent();
   m_nombreBase       = nombreBaseObjetos;

   PrintFormat("Accel: %s %s colocada en %s | SL %s | TP %s%s",
               esVenta ? "SELL LIMIT" : "BUY LIMIT",
               m_enviarOrdenes ? "#" + IntegerToString((long)ticket) : "(simulada)",
               DoubleToString(entrada,digitosSimbolo),DoubleToString(stopLoss,digitosSimbolo),
               DoubleToString(takeProfit,digitosSimbolo),
               m_enviarOrdenes ? "" : " - no se envió al broker");
   DibujarNiveles(true,false);
   return(true);
  }

//+------------------------------------------------------------------+
//| Revisa en cada tick qué pasó con la orden.                       |
//+------------------------------------------------------------------+
ENUM_RESULTADO_ORDEN COrdenEntrada::Revisar()
  {
   if(!m_activa)
      return(ORDEN_NINGUNA);

//--- MODO SIMULADO: la "ejecución" es que el precio llegue a la entrada
   if(!m_enviarOrdenes)
     {
      const bool precioLlego = (m_direccion == DIR_VENTA)
                               ? (SymbolInfoDouble(m_simbolo,SYMBOL_BID) >= m_precioEntrada)
                               : (SymbolInfoDouble(m_simbolo,SYMBOL_ASK) <= m_precioEntrada);
      if(!precioLlego)
         return(ORDEN_PENDIENTE);
      m_activa = false;
      DibujarNiveles(false,false);
      return(ORDEN_EJECUTADA);
     }

//--- MODO REAL ----------------------------------------------------------
//--- OrderSelect(ticket) es true si la orden sigue entre las PENDIENTES.
   if(OrderSelect(m_ticket))
      return(ORDEN_PENDIENTE);

//--- Ya no está pendiente: se busca en el HISTORIAL para saber si se
//--- ejecutó o se canceló. HistorySelect carga el historial de un
//--- rango de fechas; sin esa llamada, HistoryOrderSelect no la encuentra.
   HistorySelect(m_tiempoColocacion - 60,TimeCurrent() + 60);
   if(!HistoryOrderSelect(m_ticket))
      return(ORDEN_PENDIENTE);   // Historial aún no actualizado: se reintenta en el próximo tick

//--- ORDER_STATE dice cómo terminó la orden.
//--- (ENUM_ORDER_STATE) convierte el entero (long) al tipo enum.
   const ENUM_ORDER_STATE estadoFinal = (ENUM_ORDER_STATE)HistoryOrderGetInteger(m_ticket,ORDER_STATE);
   m_activa = false;
   if(estadoFinal == ORDER_STATE_FILLED || estadoFinal == ORDER_STATE_PARTIAL)
     {
      DibujarNiveles(false,false);
      return(ORDEN_EJECUTADA);
     }
   DibujarNiveles(false,true);
   return(ORDEN_CANCELADA);
  }

//+------------------------------------------------------------------+
//| Anula la orden pendiente (si existe), escribe el motivo en el    |
//| terminal y la deja dibujada en gris.                             |
//+------------------------------------------------------------------+
void COrdenEntrada::Cancelar(const string motivo)
  {
   if(!m_activa)
      return;

//--- Identificador para el mensaje: el ticket en modo real
   const string textoOrden = m_enviarOrdenes ? "#" + IntegerToString((long)m_ticket) : "(simulada)";

//--- CONTROL: solo se borra del broker si sigue pendiente
   if(m_enviarOrdenes && OrderSelect(m_ticket))
     {
      if(!m_operador.OrderDelete(m_ticket))
         PrintFormat("Accel: no se pudo borrar la orden %s (código %u: %s)",textoOrden,
                     m_operador.ResultRetcode(),m_operador.ResultRetcodeDescription());
     }

//--- MENSAJE EN EL TERMINAL: Print/PrintFormat escriben en la pestaña
//--- "Expertos" (en el probador, en "Diario").
   PrintFormat("Accel: ORDEN %s ANULADA - motivo: %s",textoOrden,motivo);

   m_activa = false;
   DibujarNiveles(false,true);
  }

//====================================================================
// SECCIÓN 7: DIBUJO
//====================================================================
// En modo real MetaTrader ya dibuja la orden pendiente con sus SL y TP.
// Estas líneas propias sirven para el modo simulado y para que queden
// en la gráfica después, al revisar una prueba en el Strategy Tester.

//+------------------------------------------------------------------+
void COrdenEntrada::DibujarNiveles(const bool prolongar,const bool cancelada)
  {
   const int    digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   const string tipoOrden      = (m_direccion == DIR_VENTA) ? "SELL LIMIT" : "BUY LIMIT";

   DibujarLinea("E",m_precioEntrada,cancelada ? m_colorCancelado : m_colorEntrada,prolongar,
                StringFormat("%s %s",tipoOrden,DoubleToString(m_precioEntrada,digitosSimbolo)));
   DibujarLinea("SL",m_precioStopLoss,cancelada ? m_colorCancelado : m_colorStopLoss,prolongar,
                "SL " + DoubleToString(m_precioStopLoss,digitosSimbolo));
   DibujarLinea("TP",m_precioTakeProfit,cancelada ? m_colorCancelado : m_colorTakeProfit,prolongar,
                "TP " + DoubleToString(m_precioTakeProfit,digitosSimbolo));
  }

//+------------------------------------------------------------------+
void COrdenEntrada::DibujarLinea(const string sufijo,const double precio,const color colorLinea,
                                 const bool prolongar,const string tooltip)
  {
   const string   nombreLinea = m_nombreBase + "_" + sufijo;
   const datetime tiempoFin   = prolongar ? m_tiempoColocacion + PeriodSeconds(PERIOD_M1) : TimeCurrent();

   if(ObjectFind(0,nombreLinea) < 0)
      ObjectCreate(0,nombreLinea,OBJ_TREND,0,m_tiempoColocacion,precio,tiempoFin,precio);
   else
      ObjectMove(0,nombreLinea,1,tiempoFin,precio);
   ObjectSetInteger(0,nombreLinea,OBJPROP_COLOR,colorLinea);
   ObjectSetInteger(0,nombreLinea,OBJPROP_STYLE,STYLE_DASHDOT);
   ObjectSetInteger(0,nombreLinea,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,nombreLinea,OBJPROP_RAY_RIGHT,prolongar);
   ObjectSetInteger(0,nombreLinea,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,nombreLinea,OBJPROP_HIDDEN,true);
   ObjectSetString(0,nombreLinea,OBJPROP_TOOLTIP,tooltip);
  }

#endif // ACCEL_ORDEN_MQH
//+------------------------------------------------------------------+
