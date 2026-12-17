//+------------------------------------------------------------------+
//|                                                          Gap.mqh |
//|                        Estrategia Accel - Gap (FVG) en M1        |
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  Busca un Gap (Fair Value Gap) en M1 en la dirección de la       |
//|  entrada y lo dibuja. La mitad del Gap es el precio de entrada.  |
//|                                                                  |
//| QUÉ ES UN GAP (FVG) DE 3 VELAS                                   |
//|  En una caída fuerte, la vela 1 y la vela 3 no llegan a tocarse: |
//|  queda un hueco de precio que la vela 2 atravesó sin pausa.      |
//|                                                                  |
//|   Gap BAJISTA (para VENTA):                                      |
//|     vela 1 (más antigua):   |   <- su LOW es el borde superior   |
//|                             ▓                                    |
//|     vela 2 (desplazamiento):▓▓▓                                  |
//|                               ▓    ░░ hueco = Gap                |
//|     vela 3 (más reciente):    |  <- su HIGH es el borde inferior |
//|   Existe si:  low(vela 1) > high(vela 3)                         |
//|                                                                  |
//|   Gap ALCISTA (para COMPRA): al revés.                           |
//|   Existe si:  high(vela 1) < low(vela 3)                         |
//|                                                                  |
//| QUÉ GAP SE ELIGE                                                 |
//|  El más reciente que cumpla:                                     |
//|   1. Va en la dirección de la entrada.                           |
//|   2. Se formó desde la vela de rechazo de M5 en adelante.        |
//|   3. Mide al menos el tamaño mínimo configurado.                 |
//|   4. El precio todavía NO volvió a su mitad (no está mitigado).  |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN E INCLUDES
//====================================================================
#ifndef ACCEL_GAP_MQH
#define ACCEL_GAP_MQH

#include "Tipos.mqh"

//====================================================================
// SECCIÓN 2: DECLARACIÓN DE LA CLASE
//====================================================================
class CGapM1
  {
private:
   //--- Configuración
   string            m_simbolo;
   ENUM_TIMEFRAMES   m_temporalidad;        // Temporalidad del Gap (M1)
   double            m_tamanoMinimo;        // Tamaño mínimo del Gap (en precio)
   color             m_colorGap;
   color             m_colorDescartado;

   //--- Estado
   bool              m_encontrado;
   ENUM_DIRECCION    m_direccion;
   double            m_precioSuperior;      // Borde superior del Gap
   double            m_precioInferior;      // Borde inferior del Gap
   datetime          m_aperturaVela1;       // Vela 1 del Gap (la más antigua)
   datetime          m_aperturaVela3;       // Vela 3 del Gap (la más reciente)
   string            m_nombreRectangulo;
   string            m_nombreMitad;

   void              Dibujar(const color colorObjetos,const bool prolongarMitad);

public:
                     CGapM1();
                    ~CGapM1() {}

   void              Configurar(const string simbolo,const ENUM_TIMEFRAMES temporalidad,const double tamanoMinimo,
                                const color colorGap,const color colorDescartado);
   void              Reiniciar();
   bool              Buscar(const ENUM_DIRECCION direccion,const datetime formadoDesde,const string nombreBaseObjetos);
   void              Descartar();
   void              Cerrar();

   //--- Consultas
   bool              Encontrado() const     { return m_encontrado; }
   double            PrecioSuperior() const { return m_precioSuperior; }
   double            PrecioInferior() const { return m_precioInferior; }
   double            PrecioMitad() const    { return (m_precioSuperior + m_precioInferior) / 2.0; }
   double            Tamano() const         { return m_precioSuperior - m_precioInferior; }
  };

//====================================================================
// SECCIÓN 3: CONSTRUCTOR Y CONFIGURACIÓN
//====================================================================
CGapM1::CGapM1() : m_simbolo(""),
                   m_temporalidad(PERIOD_M1),
                   m_tamanoMinimo(0.0),
                   m_colorGap(clrSkyBlue),
                   m_colorDescartado(clrDarkGray),
                   m_encontrado(false),
                   m_direccion(DIR_NINGUNA),
                   m_precioSuperior(0.0),
                   m_precioInferior(0.0),
                   m_aperturaVela1(0),
                   m_aperturaVela3(0),
                   m_nombreRectangulo(""),
                   m_nombreMitad("")
  {
  }

//+------------------------------------------------------------------+
void CGapM1::Configurar(const string simbolo,const ENUM_TIMEFRAMES temporalidad,const double tamanoMinimo,
                        const color colorGap,const color colorDescartado)
  {
   m_simbolo         = simbolo;
   m_temporalidad    = temporalidad;
   m_tamanoMinimo    = MathMax(tamanoMinimo,0.0);
   m_colorGap        = colorGap;
   m_colorDescartado = colorDescartado;
   Reiniciar();
  }

//+------------------------------------------------------------------+
//| Olvida el Gap actual (sin tocar el dibujo).                      |
//+------------------------------------------------------------------+
void CGapM1::Reiniciar()
  {
   m_encontrado       = false;
   m_direccion        = DIR_NINGUNA;
   m_precioSuperior   = 0.0;
   m_precioInferior   = 0.0;
   m_aperturaVela1    = 0;
   m_aperturaVela3    = 0;
   m_nombreRectangulo = "";
   m_nombreMitad      = "";
  }

//====================================================================
// SECCIÓN 4: BÚSQUEDA DEL GAP
//====================================================================

//+------------------------------------------------------------------+
//| Busca el Gap válido más reciente formado desde "formadoDesde".   |
//| Devuelve true si lo encontró (y lo dibuja).                      |
//+------------------------------------------------------------------+
bool CGapM1::Buscar(const ENUM_DIRECCION direccion,const datetime formadoDesde,const string nombreBaseObjetos)
  {
//--- RECUPERACIÓN DE DATOS ------------------------------------------
//--- Cuántas velas hay desde "formadoDesde" hasta ahora (+3 de margen
//--- para tener completas las 3 velas del Gap más antiguo posible).
   const int velasDesdeInicio = Bars(m_simbolo,m_temporalidad,formadoDesde,TimeCurrent());
   if(velasDesdeInicio <= 0)
      return(false);

   MqlRates velas[];
   ArraySetAsSeries(velas,true);   // velas[0] = vela actual, velas[1] = última cerrada
   const int velasCopiadas = CopyRates(m_simbolo,m_temporalidad,0,velasDesdeInicio + 3,velas);

//--- CONTROL: hacen falta al menos la vela actual + 3 velas cerradas
   if(velasCopiadas < 4)
      return(false);

   const bool esVenta = (direccion == DIR_VENTA);

//--- BÚSQUEDA ---------------------------------------------------------
//--- desplazamientoVela3 es la vela MÁS RECIENTE del trío.
//--- Empieza en 1 (última vela cerrada) y va hacia atrás.
//--- La vela 2 está en +1 y la vela 1 (la más antigua) en +2.
   for(int desplazamientoVela3 = 1; desplazamientoVela3 + 2 < velasCopiadas; desplazamientoVela3++)
     {
      const int desplazamientoVela1 = desplazamientoVela3 + 2;

      //--- CONTROL 2: el Gap debe haberse formado desde la vela de rechazo.
      //--- Como vamos hacia atrás, si este ya es anterior, los siguientes
      //--- también lo serán: "break" termina la búsqueda.
      if(velas[desplazamientoVela1].time < formadoDesde)
         break;

      //--- CONTROL 1: ¿hay hueco entre la vela 1 y la vela 3?
      double precioSuperior, precioInferior;
      if(esVenta)
        {
         precioSuperior = velas[desplazamientoVela1].low;    // low de la vela 1
         precioInferior = velas[desplazamientoVela3].high;   // high de la vela 3
        }
      else
        {
         precioSuperior = velas[desplazamientoVela3].low;    // low de la vela 3
         precioInferior = velas[desplazamientoVela1].high;   // high de la vela 1
        }
      if(precioSuperior <= precioInferior)
         continue;   // No hay hueco: las velas 1 y 3 se tocan

      //--- CONTROL 3: tamaño mínimo
      if(precioSuperior - precioInferior < m_tamanoMinimo)
         continue;

      //--- CONTROL 4: no mitigado. Ninguna vela posterior a la vela 3
      //--- (incluida la vela 0 en formación) llegó a la mitad del Gap.
      const double precioMitad = (precioSuperior + precioInferior) / 2.0;
      bool mitigado = false;
      for(int posterior = desplazamientoVela3 - 1; posterior >= 0; posterior--)
        {
         if((esVenta && velas[posterior].high >= precioMitad) || (!esVenta && velas[posterior].low <= precioMitad))
           {
            mitigado = true;
            break;
           }
        }
      if(mitigado)
         continue;

      //--- CAMBIO DE ESTADO: Gap encontrado
      m_encontrado       = true;
      m_direccion        = direccion;
      m_precioSuperior   = precioSuperior;
      m_precioInferior   = precioInferior;
      m_aperturaVela1    = velas[desplazamientoVela1].time;
      m_aperturaVela3    = velas[desplazamientoVela3].time;
      m_nombreRectangulo = nombreBaseObjetos + "_R";
      m_nombreMitad      = nombreBaseObjetos + "_M";
      Dibujar(m_colorGap,true);
      return(true);
     }
   return(false);
  }

//====================================================================
// SECCIÓN 5: DESCARTAR Y CERRAR
//====================================================================

//+------------------------------------------------------------------+
//| El Gap ya no vale (setup cancelado): se deja en gris.            |
//+------------------------------------------------------------------+
void CGapM1::Descartar()
  {
   if(!m_encontrado)
      return;
   Dibujar(m_colorDescartado,false);
   Reiniciar();
  }

//+------------------------------------------------------------------+
//| El Gap ya se usó (entrada activada): se deja con su color.       |
//+------------------------------------------------------------------+
void CGapM1::Cerrar()
  {
   if(!m_encontrado)
      return;
   Dibujar(m_colorGap,false);
   Reiniciar();
  }

//====================================================================
// SECCIÓN 6: DIBUJO
//====================================================================

//+------------------------------------------------------------------+
//| Rectángulo del Gap + línea punteada en su mitad (la entrada).    |
//| OBJ_RECTANGLE se define con 2 esquinas: (tiempo1, precio1) y     |
//| (tiempo2, precio2).                                              |
//+------------------------------------------------------------------+
void CGapM1::Dibujar(const color colorObjetos,const bool prolongarMitad)
  {
   const datetime finRectangulo = m_aperturaVela3 + PeriodSeconds(m_temporalidad);
   const double   precioMitad   = PrecioMitad();

//--- RECTÁNGULO ----------------------------------------------------------
   if(ObjectFind(0,m_nombreRectangulo) < 0)
      ObjectCreate(0,m_nombreRectangulo,OBJ_RECTANGLE,0,m_aperturaVela1,m_precioSuperior,
                   finRectangulo,m_precioInferior);
   ObjectSetInteger(0,m_nombreRectangulo,OBJPROP_COLOR,colorObjetos);
   ObjectSetInteger(0,m_nombreRectangulo,OBJPROP_FILL,true);    // Relleno
   ObjectSetInteger(0,m_nombreRectangulo,OBJPROP_BACK,true);    // Detrás de las velas
   ObjectSetInteger(0,m_nombreRectangulo,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,m_nombreRectangulo,OBJPROP_HIDDEN,true);
   const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   ObjectSetString(0,m_nombreRectangulo,OBJPROP_TOOLTIP,
                   StringFormat("Gap %s - %s | mitad %s",
                                DoubleToString(m_precioInferior,digitosSimbolo),
                                DoubleToString(m_precioSuperior,digitosSimbolo),
                                DoubleToString(precioMitad,digitosSimbolo)));

//--- LÍNEA DE LA MITAD ----------------------------------------------------
   const datetime finMitad = prolongarMitad ? finRectangulo : TimeCurrent();
   if(ObjectFind(0,m_nombreMitad) < 0)
      ObjectCreate(0,m_nombreMitad,OBJ_TREND,0,m_aperturaVela1,precioMitad,finMitad,precioMitad);
   else
      ObjectMove(0,m_nombreMitad,1,finMitad,precioMitad);
   ObjectSetInteger(0,m_nombreMitad,OBJPROP_COLOR,colorObjetos);
   ObjectSetInteger(0,m_nombreMitad,OBJPROP_STYLE,STYLE_DOT);
   ObjectSetInteger(0,m_nombreMitad,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,m_nombreMitad,OBJPROP_RAY_RIGHT,prolongarMitad);
   ObjectSetInteger(0,m_nombreMitad,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,m_nombreMitad,OBJPROP_HIDDEN,true);
  }

#endif // ACCEL_GAP_MQH
//+------------------------------------------------------------------+
