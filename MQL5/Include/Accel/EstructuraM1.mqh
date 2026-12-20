//+------------------------------------------------------------------+
//|                                                 EstructuraM1.mqh |
//|               Estrategia Accel - Línea de estructura (tridente)  |
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  Cuando se activa el rechazo en M5, marca en M1 la línea del     |
//|  tridente que hace de "piso" (en venta) o de "techo" (en compra).|
//|  El precio debe quedar ENTRE esa línea y la línea de H1 rota.    |
//|                                                                  |
//|  Ejemplo en VENTA (se rompió un máximo de H1):                   |
//|                                                                  |
//|     ─────────────── línea de H1 rota (arriba)                    |
//|          precio aquí, entre las dos líneas                       |
//|     ─────────────── línea de estructura M1 (abajo)               |
//|                                                                  |
//| QUÉ TRIDENTE SE ELIGE                                            |
//|  El más reciente que cumpla:                                     |
//|   1. Es fractal de mínimo (venta) o de máximo (compra) con las   |
//|      velas a izquierda y derecha configuradas (por defecto 1 y 1:|
//|      el tridente de 3 velas).                                    |
//|   2. Está entre el precio actual y la línea de H1: en venta, por |
//|      debajo del precio actual y por debajo de la línea de H1.    |
//|   3. Ninguna vela de M1 posterior cerró más allá de él (no está  |
//|      roto todavía).                                              |
//|  Si al activarse el rechazo no hay ninguno, se vuelve a buscar   |
//|  en cada vela nueva de M1 mientras el rechazo siga activo.       |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN E INCLUDES
//====================================================================
#ifndef ACCEL_ESTRUCTURA_M1_MQH
#define ACCEL_ESTRUCTURA_M1_MQH

//--- Fractales.mqh trae los tipos comunes (Tipos.mqh) y las funciones
//--- EsFractalMaximo / EsFractalMinimo, que reutilizamos aquí.
#include "Fractales.mqh"

//====================================================================
// SECCIÓN 2: DECLARACIÓN DE LA CLASE
//====================================================================
class CEstructuraM1
  {
private:
   //--- Configuración
   string            m_simbolo;
   ENUM_TIMEFRAMES   m_temporalidad;           // Temporalidad del tridente (M1)
   int               m_velasIzquierda;         // Velas a la izquierda del tridente
   int               m_velasDerecha;           // Velas a la derecha (confirmación)
   int               m_velasBusqueda;          // Cuántas velas hacia atrás se buscan tridentes
   color             m_colorLinea;
   color             m_colorDescartada;

   //--- Estado
   bool              m_marcada;                // true si hay una línea marcada
   ENUM_DIRECCION    m_direccion;
   double            m_precioLinea;
   datetime          m_tiempoTridente;         // Apertura de la vela central del tridente
   string            m_nombreLinea;            // Nombre del objeto dibujado
   string            m_nombreTexto;
   datetime          m_aperturaUltimaVela;     // Para buscar solo una vez por vela de M1

   bool              BuscarTridente(const ENUM_DIRECCION direccion,const double precioLineaH1,
                                    double &precioEncontrado,datetime &tiempoEncontrado) const;
   void              Dibujar(const color colorObjetos,const bool prolongar,const string texto);

public:
                     CEstructuraM1();
                    ~CEstructuraM1() {}

   void              Configurar(const string simbolo,const ENUM_TIMEFRAMES temporalidad,
                                const int velasIzquierda,const int velasDerecha,const int velasBusqueda,
                                const color colorLinea,const color colorDescartada);
   void              Reiniciar();
   bool              IntentarMarcar(const ENUM_DIRECCION direccion,const double precioLineaH1,
                                    const string nombreBaseObjetos);
   void              Descartar();
   void              Cerrar();

   //--- Consultas
   bool              Marcada() const        { return m_marcada; }
   double            PrecioLinea() const    { return m_precioLinea; }
   datetime          TiempoTridente() const { return m_tiempoTridente; }
   ENUM_TIMEFRAMES   Temporalidad() const   { return m_temporalidad; }
  };

//====================================================================
// SECCIÓN 3: CONSTRUCTOR Y CONFIGURACIÓN
//====================================================================
CEstructuraM1::CEstructuraM1() : m_simbolo(""),
                                 m_temporalidad(PERIOD_M1),
                                 m_velasIzquierda(1),
                                 m_velasDerecha(1),
                                 m_velasBusqueda(30),
                                 m_colorLinea(clrMediumOrchid),
                                 m_colorDescartada(clrDarkGray),
                                 m_marcada(false),
                                 m_direccion(DIR_NINGUNA),
                                 m_precioLinea(0.0),
                                 m_tiempoTridente(0),
                                 m_nombreLinea(""),
                                 m_nombreTexto(""),
                                 m_aperturaUltimaVela(0)
  {
  }

//+------------------------------------------------------------------+
void CEstructuraM1::Configurar(const string simbolo,const ENUM_TIMEFRAMES temporalidad,
                               const int velasIzquierda,const int velasDerecha,const int velasBusqueda,
                               const color colorLinea,const color colorDescartada)
  {
   m_simbolo         = simbolo;
   m_temporalidad    = temporalidad;
   m_velasIzquierda  = velasIzquierda;
   m_velasDerecha    = velasDerecha;
   m_velasBusqueda   = velasBusqueda;
   m_colorLinea      = colorLinea;
   m_colorDescartada = colorDescartada;
   Reiniciar();
  }

//+------------------------------------------------------------------+
//| Olvida la línea actual (sin tocar el dibujo) para buscar otra.   |
//| m_aperturaUltimaVela = 0 fuerza a que la próxima llamada a       |
//| IntentarMarcar busque de inmediato, sin esperar una vela nueva.  |
//+------------------------------------------------------------------+
void CEstructuraM1::Reiniciar()
  {
   m_marcada            = false;
   m_direccion          = DIR_NINGUNA;
   m_precioLinea        = 0.0;
   m_tiempoTridente     = 0;
   m_nombreLinea        = "";
   m_nombreTexto        = "";
   m_aperturaUltimaVela = 0;
  }

//====================================================================
// SECCIÓN 4: BÚSQUEDA DEL TRIDENTE
//====================================================================

//+------------------------------------------------------------------+
//| Busca el tridente válido más reciente.                           |
//| precioEncontrado y tiempoEncontrado son PARÁMETROS DE SALIDA:    |
//| llevan & para que la función pueda escribir en ellos y quien la  |
//| llama reciba los valores. La función devuelve true si encontró.  |
//+------------------------------------------------------------------+
bool CEstructuraM1::BuscarTridente(const ENUM_DIRECCION direccion,const double precioLineaH1,
                                   double &precioEncontrado,datetime &tiempoEncontrado) const
  {
//--- RECUPERACIÓN DE DATOS ------------------------------------------
   MqlRates velas[];
   ArraySetAsSeries(velas,true);   // velas[0] = vela actual, velas[1] = última cerrada
   const int velasNecesarias = m_velasBusqueda + m_velasIzquierda + 1;
   const int velasCopiadas   = CopyRates(m_simbolo,m_temporalidad,0,velasNecesarias,velas);

//--- CONTROL: datos suficientes para formar al menos un tridente
   if(velasCopiadas < m_velasIzquierda + m_velasDerecha + 2)
      return(false);

   const double precioBid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   if(precioBid <= 0.0)
      return(false);

   const bool esVenta = (direccion == DIR_VENTA);

//--- BÚSQUEDA ---------------------------------------------------------
//--- A diferencia del escaneo de H1, aquí se recorre de la vela MÁS
//--- RECIENTE hacia atrás, porque queremos el tridente más cercano.
//--- En cuanto uno cumple todo, se devuelve y se deja de buscar.
   const int desplazamientoMasReciente = m_velasDerecha + 1;   // con sus velas derechas cerradas
   const int desplazamientoMasAntiguo  = velasCopiadas - 1 - m_velasIzquierda;

   for(int desplazamiento = desplazamientoMasReciente; desplazamiento <= desplazamientoMasAntiguo; desplazamiento++)
     {
      //--- CONTROL 1: ¿es un tridente del tipo que buscamos?
      //--- En venta buscamos un PISO (mínimo); en compra, un TECHO (máximo).
      const bool esTridente = esVenta
                              ? EsFractalMinimo(velas,desplazamiento,m_velasIzquierda,m_velasDerecha)
                              : EsFractalMaximo(velas,desplazamiento,m_velasIzquierda,m_velasDerecha);
      if(!esTridente)
         continue;

      const double precioTridente = esVenta ? velas[desplazamiento].low : velas[desplazamiento].high;

      //--- CONTROL 2: entre el precio actual y la línea de H1
      const bool estaEntreLineas = esVenta
                                   ? (precioTridente < precioBid && precioTridente < precioLineaH1)
                                   : (precioTridente > precioBid && precioTridente > precioLineaH1);
      if(!estaEntreLineas)
         continue;

      //--- CONTROL 3: ninguna vela cerrada posterior lo rompió.
      //--- Se revisan desde la vela siguiente al tridente hasta la vela 1
      //--- (la vela 0 aún no tiene cierre definitivo).
      bool yaRoto = false;
      for(int posterior = desplazamiento - 1; posterior >= 1; posterior--)
        {
         const double cierrePosterior = velas[posterior].close;
         if((esVenta && cierrePosterior < precioTridente) || (!esVenta && cierrePosterior > precioTridente))
           {
            yaRoto = true;
            break;
           }
        }
      if(yaRoto)
         continue;

      //--- Encontrado: se escribe en los parámetros de salida
      precioEncontrado = precioTridente;
      tiempoEncontrado = velas[desplazamiento].time;
      return(true);
     }
   return(false);
  }

//====================================================================
// SECCIÓN 5: MARCAR Y DESCARTAR
//====================================================================

//+------------------------------------------------------------------+
//| Intenta marcar la línea. Busca como máximo una vez por vela de   |
//| M1 (un tridente solo puede aparecer al cerrar una vela).         |
//| nombreBaseObjetos lo pasa el Setup para que los objetos de esta  |
//| línea lleven su mismo prefijo y se borren con él.                |
//| Devuelve true si marcó una línea en esta llamada.                |
//+------------------------------------------------------------------+
bool CEstructuraM1::IntentarMarcar(const ENUM_DIRECCION direccion,const double precioLineaH1,
                                   const string nombreBaseObjetos)
  {
//--- CONTROL: ya hay una línea marcada
   if(m_marcada)
      return(false);

//--- DETECCIÓN DE VELA NUEVA: solo se busca una vez por vela
   const datetime aperturaVelaActual = iTime(m_simbolo,m_temporalidad,0);
   if(aperturaVelaActual == 0 || aperturaVelaActual == m_aperturaUltimaVela)
      return(false);

   double   precioTridente = 0.0;
   datetime tiempoTridente = 0;
   if(!BuscarTridente(direccion,precioLineaH1,precioTridente,tiempoTridente))
     {
      //--- No se encontró: se apunta la vela para no repetir la búsqueda
      //--- en cada tick. Se volverá a intentar en la próxima vela.
      m_aperturaUltimaVela = aperturaVelaActual;
      return(false);
     }

//--- CAMBIO DE ESTADO: línea marcada
   m_aperturaUltimaVela = aperturaVelaActual;
   m_marcada            = true;
   m_direccion          = direccion;
   m_precioLinea        = precioTridente;
   m_tiempoTridente     = tiempoTridente;
   m_nombreLinea        = nombreBaseObjetos + "_L";
   m_nombreTexto        = nombreBaseObjetos + "_T";

   Dibujar(m_colorLinea,true,"Estructura " + StringSubstr(EnumToString(m_temporalidad),7));
   return(true);
  }

//+------------------------------------------------------------------+
//| La línea deja de valer (rechazo fallido o permiso cancelado).    |
//| Se deja dibujada en gris, cortada en el momento actual.          |
//+------------------------------------------------------------------+
void CEstructuraM1::Descartar()
  {
   if(!m_marcada)
      return;
   Dibujar(m_colorDescartada,false,"Estructura descartada");
   Reiniciar();
  }

//+------------------------------------------------------------------+
//| La línea cumplió su función (entrada activada): se corta en el   |
//| momento actual pero conserva su color.                           |
//+------------------------------------------------------------------+
void CEstructuraM1::Cerrar()
  {
   if(!m_marcada)
      return;
   Dibujar(m_colorLinea,false,"Estructura " + StringSubstr(EnumToString(m_temporalidad),7));
   Reiniciar();
  }

//====================================================================
// SECCIÓN 6: DIBUJO
//====================================================================

//+------------------------------------------------------------------+
//| prolongar = true:  línea activa, se extiende a la derecha.       |
//| prolongar = false: línea terminada, se corta en el momento actual.|
//+------------------------------------------------------------------+
void CEstructuraM1::Dibujar(const color colorObjetos,const bool prolongar,const string texto)
  {
   const datetime tiempoFin = prolongar ? m_tiempoTridente + PeriodSeconds(m_temporalidad) : TimeCurrent();

//--- LÍNEA --------------------------------------------------------------
   if(ObjectFind(0,m_nombreLinea) < 0)
      ObjectCreate(0,m_nombreLinea,OBJ_TREND,0,m_tiempoTridente,m_precioLinea,tiempoFin,m_precioLinea);
   else
      ObjectMove(0,m_nombreLinea,1,tiempoFin,m_precioLinea);
   ObjectSetInteger(0,m_nombreLinea,OBJPROP_COLOR,colorObjetos);
   ObjectSetInteger(0,m_nombreLinea,OBJPROP_STYLE,STYLE_SOLID);
   ObjectSetInteger(0,m_nombreLinea,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,m_nombreLinea,OBJPROP_RAY_RIGHT,prolongar);
   ObjectSetInteger(0,m_nombreLinea,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,m_nombreLinea,OBJPROP_HIDDEN,true);

   const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   ObjectSetString(0,m_nombreLinea,OBJPROP_TOOLTIP,
                   StringFormat("Estructura %s %s | tridente %s",
                                StringSubstr(EnumToString(m_temporalidad),7),
                                DoubleToString(m_precioLinea,digitosSimbolo),
                                TimeToString(m_tiempoTridente,TIME_DATE | TIME_MINUTES)));

//--- TEXTO ----------------------------------------------------------------
//--- En venta la línea es un piso: el texto va por debajo. En compra, por encima.
   if(ObjectFind(0,m_nombreTexto) < 0)
     {
      ObjectCreate(0,m_nombreTexto,OBJ_TEXT,0,m_tiempoTridente,m_precioLinea);
      ObjectSetInteger(0,m_nombreTexto,OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,m_nombreTexto,OBJPROP_ANCHOR,
                       m_direccion == DIR_VENTA ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0,m_nombreTexto,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,m_nombreTexto,OBJPROP_HIDDEN,true);
     }
   ObjectSetString(0,m_nombreTexto,OBJPROP_TEXT,texto);
   ObjectSetInteger(0,m_nombreTexto,OBJPROP_COLOR,colorObjetos);
  }

#endif // ACCEL_ESTRUCTURA_M1_MQH
//+------------------------------------------------------------------+
