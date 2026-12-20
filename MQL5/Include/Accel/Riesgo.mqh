//+------------------------------------------------------------------+
//|                                                       Riesgo.mqh |
//|                         Estrategia Accel - Gestión de riesgo     |
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  Calcula el lote de cada orden según el modo elegido:            |
//|                                                                  |
//|  LOTE FIJO                                                       |
//|   Siempre el mismo lote. El dinero arriesgado cambia en cada     |
//|   operación, porque depende de la distancia al Stop Loss.        |
//|                                                                  |
//|  PORCENTAJE DE LA CUENTA                                         |
//|   Siempre se arriesga el mismo % de la cuenta. El lote cambia:   |
//|   con un Stop Loss corto el lote es grande y con uno largo,      |
//|   pequeño. Si salta el Stop Loss, se pierde ese % (aprox.).      |
//|                                                                  |
//|   lote = dinero a arriesgar / pérdida de 1 lote hasta el SL      |
//|                                                                  |
//|   Ejemplo: cuenta de 10 000 $, riesgo 1 % => 100 $.              |
//|   Si 1 lote pierde 25 $ desde la entrada hasta el SL,            |
//|   lote = 100 / 25 = 4 lotes.                                     |
//|                                                                  |
//| CONTROLES DE SEGURIDAD                                           |
//|  - El lote se redondea HACIA ABAJO: nunca se arriesga más de lo  |
//|    pedido por culpa del redondeo.                                |
//|  - Si incluso el lote mínimo del broker arriesga más de lo       |
//|    pedido, NO se opera (se avisa en el terminal).                |
//|  - Tope de lote propio (además del máximo del broker): protege   |
//|    de lotes enormes cuando el Stop Loss es muy corto.            |
//|  - Si no hay margen libre suficiente, NO se opera.               |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN E INCLUDES
//====================================================================
#ifndef ACCEL_RIESGO_MQH
#define ACCEL_RIESGO_MQH

#include "Tipos.mqh"

//====================================================================
// SECCIÓN 2: DECLARACIÓN DE LA CLASE
//====================================================================
class CGestorRiesgo
  {
private:
   //--- Configuración
   string            m_simbolo;
   ENUM_MODO_RIESGO  m_modo;
   double            m_loteFijo;
   double            m_porcentajeRiesgo;     // 1.0 = 1 % de la cuenta
   ENUM_BASE_RIESGO  m_base;
   double            m_loteMaximoPropio;     // Tope propio (0 = solo el máximo del broker)

   //--- Resultado del último cálculo (para mostrarlo en el terminal)
   double            m_ultimoRiesgoDinero;
   double            m_ultimoRiesgoPorcentaje;

   double            AjustarLoteAlPaso(const double lote) const;
   double            PerdidaDeUnLote(const ENUM_DIRECCION direccion,const double precioEntrada,
                                     const double precioStopLoss) const;
   double            CapitalBase() const;

public:
                     CGestorRiesgo();
                    ~CGestorRiesgo() {}

   void              Configurar(const string simbolo,const ENUM_MODO_RIESGO modo,const double loteFijo,
                                const double porcentajeRiesgo,const ENUM_BASE_RIESGO base,
                                const double loteMaximoPropio);
   bool              CalcularLote(const ENUM_DIRECCION direccion,const double precioEntrada,
                                  const double precioStopLoss,double &lote);

   //--- Consultas
   ENUM_MODO_RIESGO  Modo() const                   { return m_modo; }
   double            UltimoRiesgoDinero() const     { return m_ultimoRiesgoDinero; }
   double            UltimoRiesgoPorcentaje() const { return m_ultimoRiesgoPorcentaje; }
  };

//====================================================================
// SECCIÓN 3: CONSTRUCTOR Y CONFIGURACIÓN
//====================================================================
CGestorRiesgo::CGestorRiesgo() : m_simbolo(""),
                                 m_modo(RIESGO_PORCENTAJE),
                                 m_loteFijo(0.1),
                                 m_porcentajeRiesgo(1.0),
                                 m_base(BASE_BALANCE),
                                 m_loteMaximoPropio(0.0),
                                 m_ultimoRiesgoDinero(0.0),
                                 m_ultimoRiesgoPorcentaje(0.0)
  {
  }

//+------------------------------------------------------------------+
void CGestorRiesgo::Configurar(const string simbolo,const ENUM_MODO_RIESGO modo,const double loteFijo,
                               const double porcentajeRiesgo,const ENUM_BASE_RIESGO base,
                               const double loteMaximoPropio)
  {
   m_simbolo          = simbolo;
   m_modo             = modo;
   m_loteFijo         = loteFijo;
   m_porcentajeRiesgo = porcentajeRiesgo;
   m_base             = base;
   m_loteMaximoPropio = MathMax(loteMaximoPropio,0.0);
  }

//====================================================================
// SECCIÓN 4: FUNCIONES AUXILIARES
//====================================================================

//+------------------------------------------------------------------+
//| Redondea el lote HACIA ABAJO al "paso" del símbolo (p. ej. 0.01).|
//+------------------------------------------------------------------+
double CGestorRiesgo::AjustarLoteAlPaso(const double lote) const
  {
   const double pasoLote = SymbolInfoDouble(m_simbolo,SYMBOL_VOLUME_STEP);
   if(pasoLote <= 0.0)
      return(lote);
//--- MathFloor redondea hacia abajo. Se suma una tolerancia mínima para
//--- que, por ejemplo, 0.3 / 0.1 = 2.9999999 no se convierta en 2.
   const double cantidadPasos = MathFloor(lote / pasoLote + 1e-9);
   return(NormalizeDouble(cantidadPasos * pasoLote,8));
  }

//+------------------------------------------------------------------+
//| Dinero que se pierde con 1 lote si el precio va de la entrada    |
//| al Stop Loss. Devuelve un valor positivo (0 si no se pudo).      |
//+------------------------------------------------------------------+
double CGestorRiesgo::PerdidaDeUnLote(const ENUM_DIRECCION direccion,const double precioEntrada,
                                      const double precioStopLoss) const
  {
//--- OrderCalcProfit(tipo, símbolo, volumen, precioApertura, precioCierre, resultado)
//--- calcula la ganancia (o pérdida, si es negativa) en la MONEDA DE LA
//--- CUENTA, con las conversiones de divisa ya hechas. Es la forma más
//--- fiable porque el valor del punto cambia según el broker y el símbolo.
   const ENUM_ORDER_TYPE tipoOrden = (direccion == DIR_VENTA) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   double resultado = 0.0;
   if(OrderCalcProfit(tipoOrden,m_simbolo,1.0,precioEntrada,precioStopLoss,resultado) && resultado != 0.0)
      return(MathAbs(resultado));

//--- Plan B: con el valor del tick.
//--- SYMBOL_TRADE_TICK_VALUE = dinero que vale 1 tick con 1 lote.
//--- distancia / tamaño del tick = cuántos ticks hay hasta el SL.
   const double valorTick  = SymbolInfoDouble(m_simbolo,SYMBOL_TRADE_TICK_VALUE);
   const double tamanoTick = SymbolInfoDouble(m_simbolo,SYMBOL_TRADE_TICK_SIZE);
   if(valorTick <= 0.0 || tamanoTick <= 0.0)
      return(0.0);
   return(MathAbs(precioEntrada - precioStopLoss) / tamanoTick * valorTick);
  }

//+------------------------------------------------------------------+
//| Balance o equity, según la configuración.                        |
//| AccountInfoDouble lee datos de la cuenta conectada.              |
//+------------------------------------------------------------------+
double CGestorRiesgo::CapitalBase() const
  {
   return(m_base == BASE_EQUITY ? AccountInfoDouble(ACCOUNT_EQUITY)
                                : AccountInfoDouble(ACCOUNT_BALANCE));
  }

//====================================================================
// SECCIÓN 5: CÁLCULO DEL LOTE
//====================================================================

//+------------------------------------------------------------------+
//| Calcula el lote para una orden. "lote" es parámetro de salida.   |
//| Devuelve false (y explica el motivo en el terminal) si no se     |
//| debe operar.                                                     |
//+------------------------------------------------------------------+
bool CGestorRiesgo::CalcularLote(const ENUM_DIRECCION direccion,const double precioEntrada,
                                 const double precioStopLoss,double &lote)
  {
   lote = 0.0;
   m_ultimoRiesgoDinero     = 0.0;
   m_ultimoRiesgoPorcentaje = 0.0;

//--- RECUPERACIÓN DE DATOS: límites de volumen del símbolo en este broker
   const double loteMinimoBroker = SymbolInfoDouble(m_simbolo,SYMBOL_VOLUME_MIN);
   const double loteMaximoBroker = SymbolInfoDouble(m_simbolo,SYMBOL_VOLUME_MAX);
   const double capital          = CapitalBase();
//--- AccountInfoString(ACCOUNT_CURRENCY) = moneda de la cuenta (USD, EUR...)
   const string moneda           = AccountInfoString(ACCOUNT_CURRENCY);

//--- CONTROL: pérdida por lote calculable
   const double perdidaUnLote = PerdidaDeUnLote(direccion,precioEntrada,precioStopLoss);
   if(perdidaUnLote <= 0.0 || capital <= 0.0)
     {
      Print("Accel: no se pudo calcular el riesgo (pérdida por lote o capital no disponibles)");
      return(false);
     }

//--- CÁLCULO SEGÚN EL MODO ----------------------------------------------
   double loteCalculado;
   if(m_modo == RIESGO_LOTE_FIJO)
     {
      loteCalculado = AjustarLoteAlPaso(m_loteFijo);
      //--- CONTROL: el lote fijo no puede ser menor que el mínimo del broker
      if(loteCalculado < loteMinimoBroker)
        {
         PrintFormat("Accel: el lote fijo %.2f es menor que el mínimo del broker (%.2f)",
                     m_loteFijo,loteMinimoBroker);
         return(false);
        }
     }
   else   // RIESGO_PORCENTAJE
     {
      const double dineroArriesgar = capital * m_porcentajeRiesgo / 100.0;
      loteCalculado = AjustarLoteAlPaso(dineroArriesgar / perdidaUnLote);

      //--- CONTROL: si ni el lote mínimo cabe en el riesgo, no se opera
      if(loteCalculado < loteMinimoBroker)
        {
         const double riesgoConLoteMinimo = perdidaUnLote * loteMinimoBroker;
         PrintFormat("Accel: operación descartada, el lote mínimo (%.2f) arriesgaría %.2f %s (%.2f %%), "
                     "más que el %.2f %% configurado",
                     loteMinimoBroker,riesgoConLoteMinimo,moneda,riesgoConLoteMinimo / capital * 100.0,
                     m_porcentajeRiesgo);
         return(false);
        }
     }

//--- CONTROL: topes de lote (el del broker y el propio) --------------------
   if(m_loteMaximoPropio > 0.0 && loteCalculado > m_loteMaximoPropio)
     {
      PrintFormat("Accel: lote %.2f limitado por el tope propio a %.2f",loteCalculado,m_loteMaximoPropio);
      loteCalculado = AjustarLoteAlPaso(m_loteMaximoPropio);
     }
   if(loteCalculado > loteMaximoBroker)
     {
      PrintFormat("Accel: lote %.2f limitado por el máximo del broker a %.2f",loteCalculado,loteMaximoBroker);
      loteCalculado = AjustarLoteAlPaso(loteMaximoBroker);
     }

//--- CONTROL: margen libre suficiente --------------------------------------
//--- OrderCalcMargin calcula el margen que exige abrir ese lote.
   const ENUM_ORDER_TYPE tipoOrden = (direccion == DIR_VENTA) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   double margenNecesario = 0.0;
   if(OrderCalcMargin(tipoOrden,m_simbolo,loteCalculado,precioEntrada,margenNecesario))
     {
      const double margenLibre = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(margenNecesario > margenLibre)
        {
         PrintFormat("Accel: operación descartada, el lote %.2f necesita %.2f %s de margen y hay %.2f libres",
                     loteCalculado,margenNecesario,moneda,margenLibre);
         return(false);
        }
     }

//--- RESULTADO ------------------------------------------------------------
   lote                     = loteCalculado;
   m_ultimoRiesgoDinero     = perdidaUnLote * loteCalculado;
   m_ultimoRiesgoPorcentaje = m_ultimoRiesgoDinero / capital * 100.0;
   return(true);
  }

#endif // ACCEL_RIESGO_MQH
//+------------------------------------------------------------------+
